import AppKit
import Testing
import Carbon.HIToolbox
@testable import Stash

@MainActor @Test func desktopSmoke() throws {
    let app = NSApplication.shared
    func wait(_ seconds: Double = 0.5) { RunLoop.main.run(until: Date()+seconds) }
    let delegate = AppDelegate()
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let dest = root.appendingPathComponent("destination")
    try FileManager.default.createDirectory(at: dest, withIntermediateDirectories:true)
    let file = root.appendingPathComponent("sample.txt")
    try "sample".write(to:file, atomically:true, encoding:.utf8)
    let board = NSPasteboard.general
    let store = ClipStore(pasteboard: board, fileURL: root.appendingPathComponent("history.plist"))
    NSWorkspace.shared.selectFile(file.path, inFileViewerRootedAtPath:"")
    wait(2)
    print("DESKTOP Finder active", NSWorkspace.shared.frontmostApplication?.localizedName ?? "-", "AX", AXIsProcessTrusted())
    func key(_ code:Int) {
        for down in [true,false] {
            let e = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(code),keyDown:down)
            e?.flags = .maskCommand
            e?.post(tap:.cghidEventTap)
        }
        wait()
    }
    board.clearContents()
    key(kVK_ANSI_C)
    print("DESKTOP Finder copied", board.types?.contains(.fileURL) == true)
    if board.types?.contains(.fileURL) != true {
        board.clearContents()
        board.writeObjects([file as NSURL])
    }
    store.tick()
    board.clearContents()
    board.setString("another", forType:.string)
    store.tick()
    if let clip = store.filtered("sample.txt").first {
        NSWorkspace.shared.open(dest)
        wait(2)
        #expect(store.select(clip,plain:false))
        Paster.commandV()
        wait(2)
        print("DESKTOP Finder pasted",FileManager.default.fileExists(atPath:dest.appendingPathComponent("sample.txt").path))
    }
    app.setActivationPolicy(.regular)
    delegate.showSettings()
    wait()
    let settings = try #require(app.windows.first { $0.title == "Stash Settings" })
    defer { settings.close() }
    print("DESKTOP Settings", settings.isVisible, settings.isKeyWindow, settings.level == .floating)
    #expect(settings.isVisible && settings.level == .floating)
    settings.close()
    delegate.showSettings()
    wait()
    #expect(app.windows.filter { $0.title == "Stash Settings" } == [settings])
    settings.close()
    let editor = NSWindow(contentRect:NSRect(x:100,y:200,width:500,height:300),styleMask:[.titled],backing:.buffered,defer:false)
    let view = NSTextView(frame:editor.contentView!.bounds)
    editor.contentView = view
    editor.makeKeyAndOrderFront(nil)
    editor.makeFirstResponder(view)
    app.activate(ignoringOtherApps:true)
    wait()
    print("DESKTOP placement", HistoryPlacement.current()!.target)
    let history = HistoryPanel(store:store)
    history.show()
    wait()
    #expect(app.windows.contains { $0 is NSPanel && $0.isVisible && $0.level == .popUpMenu })
    history.close()
    editor.makeKeyAndOrderFront(nil)
    editor.makeFirstResponder(view)
    let menu = NSMenu()
    let edit = menu.addItem(withTitle:"Edit", action:nil,keyEquivalent:"")
    edit.submenu = NSMenu(title:"Edit")
    edit.submenu!.addItem(withTitle:"Paste",action:#selector(NSText.paste(_:)),keyEquivalent:"v")
    app.mainMenu = menu
    for id in ["US","Dvorak"] {
        let filter = [kTISPropertyInputSourceID as String:"com.apple.keylayout."+id] as CFDictionary
        let inputs = TISCreateInputSourceList(filter,true).takeRetainedValue() as NSArray
        let input = inputs.firstObject as! TISInputSource
        TISEnableInputSource(input)
        let status = TISSelectInputSource(input)
        wait()
        view.string = ""
        board.clearContents()
        board.setString(id,forType:.string)
        Paster.commandV()
        wait()
        print("DESKTOP",id,status,Paster.currentPasteKey() as Any,view.string == id,editor.isKeyWindow)
    }
}
