#include <windows.h>
#include <DispatcherQueue.h>
#include <windows.ui.composition.interop.h>
#include <windows.graphics.effects.interop.h>
#include <d2d1effects.h>
#include <winrt/Windows.Graphics.Effects.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.System.h>
#include <winrt/Windows.UI.Composition.h>
#include <winrt/Windows.UI.Composition.Desktop.h>
#include "multi_view_desktop.h"

#pragma comment(lib, "windowsapp.lib")
#pragma comment(lib, "dxguid.lib")
#pragma comment(lib, "CoreMessaging.lib")

namespace multi_view_desktop {
namespace composition = winrt::Windows::UI::Composition;
namespace system_api = winrt::Windows::System;
namespace effects = winrt::Windows::Graphics::Effects;
namespace abi_effects = ABI::Windows::Graphics::Effects;

// Supply the Direct2D blur to Windows Composition without a Win2D dependency.
struct BlurEffect : winrt::implements<BlurEffect, effects::IGraphicsEffect,
    effects::IGraphicsEffectSource, abi_effects::IGraphicsEffectD2D1Interop> {
    winrt::hstring name{L"Blur"};
    composition::CompositionEffectSourceParameter input{L"Desktop"};
    winrt::hstring Name() const { return name; }
    void Name(winrt::hstring const& value) { name = value; }
    HRESULT __stdcall GetEffectId(GUID* id) noexcept override {
        *id = CLSID_D2D1GaussianBlur;
        return S_OK;
    }
    HRESULT __stdcall GetNamedPropertyMapping(LPCWSTR, UINT*,
        abi_effects::GRAPHICS_EFFECT_PROPERTY_MAPPING*) noexcept override {
        return E_INVALIDARG;
    }
    HRESULT __stdcall GetPropertyCount(UINT* count) noexcept override {
        *count = 3;
        return S_OK;
    }
    HRESULT __stdcall GetProperty(UINT index,
        ABI::Windows::Foundation::IPropertyValue** value) noexcept override {
        using winrt::Windows::Foundation::PropertyValue;
        try {
            if (index >= 3) return E_INVALIDARG;
            auto property = index == D2D1_GAUSSIANBLUR_PROP_STANDARD_DEVIATION
                ? PropertyValue::CreateSingle(12.0f)
                : PropertyValue::CreateUInt32(index == D2D1_GAUSSIANBLUR_PROP_OPTIMIZATION
                    ? static_cast<UINT>(D2D1_GAUSSIANBLUR_OPTIMIZATION_BALANCED)
                    : static_cast<UINT>(D2D1_BORDER_MODE_HARD));
            return winrt::get_unknown(property)->QueryInterface(IID_PPV_ARGS(value));
        } catch (...) { return winrt::to_hresult(); }
    }
    HRESULT __stdcall GetSourceCount(UINT* count) noexcept override {
        *count = 1;
        return S_OK;
    }
    HRESULT __stdcall GetSource(UINT index,
        abi_effects::IGraphicsEffectSource** source) noexcept override {
        if (index != 0) return E_INVALIDARG;
        return winrt::get_unknown(input)->QueryInterface(IID_PPV_ARGS(source));
    }
};

struct PopupBackdrop {
    HWND glass = nullptr;
    composition::Compositor compositor;
    composition::Desktop::DesktopWindowTarget target{nullptr};
    composition::SpriteVisual panel{nullptr};
    composition::CompositionRoundedRectangleGeometry shape{nullptr};

    // Keep this surface below Flutter. Sharing its target with the redirected
    // Flutter HWND can render an opaque black background on Windows 11.
    void Initialize() {
        glass = CreateWindowExW(WS_EX_NOREDIRECTIONBITMAP | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW |
            WS_EX_TRANSPARENT, L"STATIC", L"", WS_POPUP | WS_DISABLED, 0, 0, 1, 1, nullptr, nullptr,
            GetModuleHandle(nullptr), nullptr);
        if (!glass) winrt::throw_last_error();
        const BOOL enabled = TRUE;
        winrt::check_hresult(DwmSetWindowAttribute(glass, DWMWA_USE_HOSTBACKDROPBRUSH,
                                                  &enabled, sizeof(enabled)));
        auto desktop = compositor.as<ABI::Windows::UI::Composition::Desktop::ICompositorDesktopInterop>();
        winrt::check_hresult(desktop->CreateDesktopWindowTarget(glass, TRUE,
            reinterpret_cast<ABI::Windows::UI::Composition::Desktop::IDesktopWindowTarget**>(
                winrt::put_abi(target))));
        panel = compositor.CreateSpriteVisual();
        shape = compositor.CreateRoundedRectangleGeometry();
        panel.Clip(compositor.CreateGeometricClip(shape));
        auto factory = compositor.CreateEffectFactory(winrt::make<BlurEffect>());
        auto brush = factory.CreateBrush();
        brush.SetSourceParameter(L"Desktop", compositor.CreateHostBackdropBrush());
        panel.Brush(brush);
        target.Root(panel);
    }
    ~PopupBackdrop() { if (glass) DestroyWindow(glass); }
};

void MultiViewDesktop::SyncPopupBackdrop(HWND hwnd) {
    if (!popup_backdrop_) return;
    HWND glass = popup_backdrop_->glass;
    RECT rect{};
    if (!IsWindowVisible(hwnd) || IsIconic(hwnd) || !GetWindowRect(hwnd, &rect)) {
        ShowWindow(glass, SW_HIDE);
        return;
    }
    SetWindowPos(glass, hwnd, rect.left, rect.top, rect.right - rect.left,
                 rect.bottom - rect.top, SWP_NOACTIVATE | SWP_SHOWWINDOW);
}

void MultiViewDesktop::UpdatePopupBackdrop(HWND hwnd, int width, int height,
                                           int inset, int diameter) {
    // Clip the composition visual itself. A window region alone does not
    // prevent an accent policy from blurring the transparent corners.
    if (!popup_blur_ || popup_acrylic_) {
        popup_backdrop_.reset();
        return;
    }
    try {
        if (!popup_backdrop_) {
            if (!system_api::DispatcherQueue::GetForCurrentThread()) {
                static thread_local system_api::DispatcherQueueController queue{nullptr};
                DispatcherQueueOptions options{sizeof(DispatcherQueueOptions),
                    DQTYPE_THREAD_CURRENT, DQTAT_COM_STA};
                winrt::check_hresult(CreateDispatcherQueueController(options,
                    reinterpret_cast<ABI::Windows::System::IDispatcherQueueController**>(
                        winrt::put_abi(queue))));
            }
            auto backdrop = std::make_shared<PopupBackdrop>();
            backdrop->Initialize();
            popup_backdrop_ = std::move(backdrop);
        }
        const float left = static_cast<float>(inset);
        const float radius = diameter * 0.5f;
        const winrt::Windows::Foundation::Numerics::float2 size{
            width - 2 * left, height - 2 * left};
        popup_backdrop_->shape.Size(size);
        popup_backdrop_->shape.CornerRadius({radius, radius});
        popup_backdrop_->panel.Offset({left, left, 0});
        popup_backdrop_->panel.Size(size);
        SyncPopupBackdrop(hwnd);
    } catch (const winrt::hresult_error&) {
        // Unsupported backdrop brushes leave the Flutter tint visible.
        popup_backdrop_.reset();
    }
}
}  // namespace multi_view_desktop
