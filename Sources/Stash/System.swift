import AppKit
import Carbon.HIToolbox

/// Global hotkeys through Carbon: no permission needed.
enum HotKeys {
    private static var handlers: [UInt32: () -> Void] = [:]
    private static var refs: [EventHotKeyRef?] = []

    static func register(keyCode: Int, modifiers: Int, _ handler: @escaping () -> Void) {
        if handlers.isEmpty {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var hotKey = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
                HotKeys.handlers[hotKey.id]?()
                return noErr
            }, 1, &spec, nil, nil)
        }
        let id = UInt32(handlers.count + 1)
        handlers[id] = handler
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), EventHotKeyID(signature: 0x5354_5348, id: id),
                                         GetApplicationEventTarget(), 0, &ref)
        if status != noErr { NSLog("Stash: hotkey \(keyCode) is taken by another app (\(status))") }
        refs.append(ref)
    }
}

/// Sends Command V to the frontmost app. Needs the Accessibility permission.
enum Paster {
    /// Marks our own Command V so the Paste Stack doesn't count it as the user's.
    static let tag: Int64 = 0x5354_4153

    @discardableResult
    static func isTrusted(prompt: Bool) -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": prompt] as CFDictionary)
    }

    // Resolve at paste time so switching input sources never leaves a stale shortcut.
    // Command can change the mapping itself (e.g. Dvorak – QWERTY ⌘).
    static func pasteKey(in input: TISInputSource) -> CGKeyCode? {
        guard let property = TISGetInputSourceProperty(input, kTISPropertyUnicodeKeyLayoutData) else {
            return nil
        }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(data) else { return nil }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
        let keyboard = UInt32(LMGetKbdType())
        return withExtendedLifetime(data) {
            for key in CGKeyCode(0)...CGKeyCode(127) {
                var deadKey: UInt32 = 0
                var length = 0
                var character: UniChar = 0
                let status = UCKeyTranslate(layout, key, UInt16(kUCKeyActionDown),
                                            UInt32(cmdKey >> 8), keyboard,
                                            UInt32(kUCKeyTranslateNoDeadKeysMask), &deadKey,
                                            1, &length, &character)
                if status == noErr, length == 1, character == 0x76 || character == 0x56 {
                    return key
                }
            }
            return nil
        }
    }

    static func currentPasteKey() -> CGKeyCode? {
        guard let input = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue() else { return nil }
        return pasteKey(in: input)
    }

    static func commandV() {
        // Leave the selection on the clipboard if we cannot identify a safe shortcut.
        guard let key = currentPasteKey() else { return }
        let source = CGEventSource(stateID: .combinedSessionState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)
            event?.flags = .maskCommand
            event?.setIntegerValueField(.eventSourceUserData, value: tag)
            event?.post(tap: .cgAnnotatedSessionEventTap)
        }
    }

    static func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}
