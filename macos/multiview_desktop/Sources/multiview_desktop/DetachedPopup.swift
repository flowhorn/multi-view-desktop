import Cocoa
import FlutterMacOS

// Refusing key status alone still allows AppKit to activate the application.
// AppKit needs the nonactivatingPanel style when the panel is constructed.
final class DetachedPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class PopupBackdrop: NSVisualEffectView {
    var radius: CGFloat = 0

    override func layout() {
        super.layout()
        layer?.cornerRadius = min(radius, min(bounds.width, bounds.height) / 2)
    }
}

extension MultiviewDesktopImpl {
    func configureDetachedPopup(_ args: [String: Any], result: FlutterResult) {
        guard let id = args["viewId"] as? Int64,
              let inset = args["inset"] as? Double,
              let radius = args["radius"] as? Double else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "Invalid popup geometry", details: nil))
            return
        }
        guard let window = windows[id] as? DetachedPanel,
              let controller = window.contentViewController as? FlutterViewController else {
            result(FlutterError(code: "NO_POPUP", message: "Expected a live popup", details: id))
            return
        }
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let host = controller.view
        let existing = host.subviews.compactMap { $0 as? PopupBackdrop }.first
        if let dark = args["dark"] as? Bool {
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let effect = existing ?? PopupBackdrop()
            effect.frame = host.bounds.insetBy(dx: inset, dy: inset)
            effect.autoresizingMask = [.width, .height]
            effect.blendingMode = .behindWindow
            effect.material = .popover
            effect.alphaValue = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? 1 : 0.95
            effect.state = .active
            effect.wantsLayer = true
            effect.layer?.masksToBounds = true
            effect.radius = radius
            effect.needsLayout = true
            if existing == nil { host.addSubview(effect, positioned: .below, relativeTo: nil) }
        } else {
            existing?.removeFromSuperview()
            window.appearance = nil
        }
        window.orderFrontRegardless()
        result(nil)
    }
}
