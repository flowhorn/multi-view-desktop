#pragma once

#include <windows.h>
#include <uiautomationclient.h>
#include <wrl/client.h>
#include <cstdint>

namespace multi_view_desktop {
class TextFocus {
 public:
  // Zero indicates that no eligible text field was available.
  int64_t Capture() {
    field_.Reset();
    owner_ = GetForegroundWindow();
    if (!owner_ || !ReadField(&field_) || GetForegroundWindow() != owner_) {
      field_.Reset();
      return 0;
    }
    return ++generation_;
  }

  bool Matches(int64_t token) {
    if (!field_ || token != generation_ || GetForegroundWindow() != owner_) {
      return false;
    }
    Microsoft::WRL::ComPtr<IUIAutomationElement> focused;
    if (!ReadField(&focused)) return false;
    BOOL equal = FALSE;
    return SUCCEEDED(client_->CompareElements(field_.Get(), focused.Get(), &equal)) &&
           equal && GetForegroundWindow() == owner_;
  }

 private:
  bool ReadField(IUIAutomationElement** out) {
    if (!client_ && FAILED(CoCreateInstance(__uuidof(CUIAutomation), nullptr,
            CLSCTX_INPROC_SERVER, IID_PPV_ARGS(client_.GetAddressOf())))) {
      return false;
    }
    if (FAILED(client_->GetFocusedElement(out)) || !*out) return false;
    BOOL secure = TRUE;
    CONTROLTYPEID type = 0;
    return SUCCEEDED((*out)->get_CurrentIsPassword(&secure)) && !secure &&
           SUCCEEDED((*out)->get_CurrentControlType(&type)) &&
           (type == UIA_EditControlTypeId || type == UIA_DocumentControlTypeId);
  }

  Microsoft::WRL::ComPtr<IUIAutomation> client_;
  Microsoft::WRL::ComPtr<IUIAutomationElement> field_;
  HWND owner_ = nullptr;
  int64_t generation_ = 0;
};
}  // namespace multi_view_desktop
