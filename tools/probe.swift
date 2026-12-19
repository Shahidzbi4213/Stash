import AppKit
import Carbon.HIToolbox
func key(_ code:CGKeyCode,_ flags:CGEventFlags = []) {
 for d in [true,false] {
 let e = CGEvent(keyboardEventSource:nil,virtualKey:code,keyDown:d)!
 e.flags = flags
 e.post(tap:.cghidEventTap)
 }
 sleep(1)
}
func windows() -> [(Int,CGRect)] {
 let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly,kCGNullWindowID) as! [[String:Any]]
 return list.compactMap { w in
 guard w[kCGWindowOwnerName as String] as? String == "Stash" else {return nil}
 return (w[kCGWindowNumber as String] as! Int,CGRect(dictionaryRepresentation:w[kCGWindowBounds as String] as! CFDictionary)!)
 }
}
let front = NSWorkspace.shared.frontmostApplication!
let ax = AXUIElementCreateApplication(front.processIdentifier)
var focused: CFTypeRef?
AXUIElementCopyAttributeValue(ax,kAXFocusedUIElementAttribute as CFString,&focused)
let field = focused as! AXUIElement
func value() -> String {
 var v: CFTypeRef?
 AXUIElementCopyAttributeValue(field,kAXValueAttribute as CFString,&v)
 return v as? String ?? ""
}
print("DESKTOP",front.localizedName!,windows())
for id in ["US","Dvorak"] {
 let filter = [kTISPropertyInputSourceID as String:"com.apple.keylayout."+id] as CFDictionary
 let inputs = TISCreateInputSourceList(filter,true).takeRetainedValue() as NSArray
 let input = inputs.firstObject as! TISInputSource
 TISEnableInputSource(input)
 let status = TISSelectInputSource(input)
 sleep(1)
 NSPasteboard.general.clearContents()
 NSPasteboard.general.setString(id,forType:.string)
 sleep(1)
 key(9,.maskAlternate)
 print("DESKTOP panel",windows())
 key(36)
 print("DESKTOP paste",id,status,value().contains(id),windows())
 key(53)
}
for _ in 0..<2 {
 guard let r = windows().first(where:{$0.1.minY < 40 && $0.1.width < 60})?.1 else {break}
 for t in [CGEventType.leftMouseDown,.leftMouseUp] {
 CGEvent(mouseEventSource:nil,mouseType:t,mouseCursorPosition:CGPoint(x:r.midX,y:r.midY),mouseButton:.left)!.post(tap:.cghidEventTap)
 }
 sleep(1)
 for _ in 0..<5 { key(125) }; key(36)
 print("DESKTOP settings", NSWorkspace.shared.frontmostApplication?.localizedName ?? "-", windows())
}
