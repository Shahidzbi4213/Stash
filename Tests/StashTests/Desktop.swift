import AppKit
import Testing
import Carbon.HIToolbox
@testable import Stash

@MainActor @Test func desktopSmoke() throws {
    let app = NSApplication.shared
    func wait(_ seconds: Double = 0.5) { let end = Date()+seconds
        while Date() < end {
            if let event = app.nextEvent(matching:.any, until:end, inMode:.default, dequeue:true) { app.sendEvent(event) }
        } }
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
    app.finishLaunching()
    wait()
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
    let task = Process()
    task.executableURL = URL(fileURLWithPath:"/usr/bin/open")
    task.arguments = ["-a","TextEdit",file.path]
    try task.run()
    wait(3)
    let front = try #require(NSWorkspace.shared.frontmostApplication)
    print("DESKTOP front", front.localizedName ?? "-")
    let ax = AXUIElementCreateApplication(front.processIdentifier)
    var focused: CFTypeRef?
    guard AXUIElementCopyAttributeValue(ax,kAXFocusedUIElementAttribute as CFString,&focused) == .success else {
        Issue.record("no focused text"); return
    }
    let field = focused as! AXUIElement
    func value() -> String {
        var result: CFTypeRef?
        AXUIElementCopyAttributeValue(field,kAXValueAttribute as CFString,&result)
        return result as? String ?? ""
    }
    print("DESKTOP placement",HistoryPlacement.current()!.target, value() == "sample")
    let history = HistoryPanel(store:store)
    for id in ["US","Dvorak"] {
        let filter = [kTISPropertyInputSourceID as String:"com.apple.keylayout."+id] as CFDictionary
        let inputs = TISCreateInputSourceList(filter,true).takeRetainedValue() as NSArray
        let input = inputs.firstObject as! TISInputSource
        TISEnableInputSource(input)
        let status = TISSelectInputSource(input)
        wait()
        let clip = Clip(kind:.text,text:id)
        store.add(clip)
        history.show()
        wait()
        print("DESKTOP panel",app.windows.first { $0 is NSPanel && $0.isVisible }?.frame as Any)
        key(kVK_Return)
        wait()
        print("DESKTOP history paste",id,value().contains(id))
        history.close()
        board.clearContents()
        board.setString("direct"+id,forType:.string)
        Paster.commandV()
        wait()
        print("DESKTOP",id,status,Paster.currentPasteKey() as Any,value().contains("direct"+id), NSWorkspace.shared.frontmostApplication?.localizedName ?? "-")
    }
}
