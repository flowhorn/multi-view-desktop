import ApplicationServices
import Foundation

/// Retain only the most recent control identity, never its contents.
final class TextFocus {
    private struct Target {
        let control: AXUIElement
        let window: AXUIElement

        init?() {
            guard AXIsProcessTrusted() else { return nil }
            let system = AXUIElementCreateSystemWide()
            guard let focus = Self.read(system, kAXFocusedUIElementAttribute),
                  CFGetTypeID(focus) == AXUIElementGetTypeID() else { return nil }
            let field = focus as! AXUIElement
            guard let role = Self.read(field, kAXRoleAttribute) as? String,
                  [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role),
                  Self.read(field, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole,
                  let owner = Self.read(field, kAXWindowAttribute),
                  CFGetTypeID(owner) == AXUIElementGetTypeID() else { return nil }
            control = field
            window = owner as! AXUIElement
        }

        private static func read(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
            var result: CFTypeRef?
            let status = AXUIElementCopyAttributeValue(element, name as CFString, &result)
            return status == .success ? result : nil
        }
    }

    private var target: Target?
    private var generation: Int64 = 0

    func capture() -> Int64? {
        target = Target()
        generation &+= 1
        return target == nil ? nil : generation
    }

    func matches(_ token: Int64) -> Bool {
        guard token == generation, let target, let current = Target() else { return false }
        return CFEqual(current.window, target.window) && CFEqual(current.control, target.control)
    }
}
