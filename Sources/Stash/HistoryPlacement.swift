import AppKit
import ApplicationServices

struct HistoryPlacement {
    let target: CGRect
    let visibleFrame: CGRect

    @MainActor
    static func current() -> HistoryPlacement? {
        let screens = NSScreen.screens
        if let primary = screens.first, let bounds = focusedTextBounds(),
           let caret = appKitCaret(bounds, primaryTop: primary.frame.maxY),
           let screen = screens.first(where: { $0.frame.contains(CGPoint(x: caret.minX, y: caret.midY)) }) {
            return HistoryPlacement(target: caret, visibleFrame: screen.visibleFrame)
        }
        let mouse = NSEvent.mouseLocation
        guard let screen = screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        else { return nil }
        return HistoryPlacement(target: CGRect(origin: mouse, size: .zero), visibleFrame: screen.visibleFrame)
    }

    // Accessibility uses the top left of the primary display, even on other displays.
    static func appKitCaret(_ bounds: CGRect, primaryTop: CGFloat) -> CGRect? {
        guard bounds.origin.x.isFinite, bounds.origin.y.isFinite,
              bounds.height.isFinite, bounds.height > 0, bounds.width.isFinite else { return nil }
        return CGRect(x: bounds.minX, y: primaryTop - bounds.maxY, width: bounds.width, height: bounds.height)
    }

    func topLeft(for size: CGSize) -> CGPoint {
        let area = visibleFrame.insetBy(dx: 8, dy: 8)
        let x = max(area.minX, min(target.minX, area.maxX - size.width))
        var top = target.minY
        // Flip above the caret when the panel would obscure the current line.
        if target.height > 0, top - size.height < area.minY, target.maxY + size.height <= area.maxY {
            top = target.maxY + size.height
        }
        return CGPoint(x: x, y: min(area.maxY, max(top, area.minY + size.height)))
    }

    @MainActor
    private static func focusedTextBounds() -> CGRect? {
        guard AXIsProcessTrusted(), let front = NSWorkspace.shared.frontmostApplication else { return nil }
        let app = AXUIElementCreateApplication(front.processIdentifier)
        // Don't let a hung application stall Option-V for the default AX timeout.
        AXUIElementSetMessagingTimeout(app, 0.1)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.1)
        var selection: CFTypeRef?
        var bounds: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &selection) == .success,
              let selection,
              AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString,
                                                         selection, &bounds) == .success,
              let bounds, CFGetTypeID(bounds) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(bounds as! AXValue, .cgRect, &rect) else { return nil }
        return rect
    }
}
