import Cocoa
// Uso: entrada clicar X Y | mover X Y | digitar TEXTO | tecla CODIGO | janelas
let a = CommandLine.arguments
func post(_ e: CGEvent?) { e?.post(tap: .cghidEventTap); usleep(20_000) }
switch a[1] {
case "clicar", "mover":
    let p = CGPoint(x: Double(a[2])!, y: Double(a[3])!)
    let from = CGEvent(source: nil)!.location
    for i in 1...20 {
        let t = Double(i) / 20
        post(CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: from.x + (p.x - from.x) * t, y: from.y + (p.y - from.y) * t), mouseButton: .left))
    }
    if a[1] == "clicar" {
        post(CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: p, mouseButton: .left)); usleep(60_000)
        post(CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: p, mouseButton: .left))
    }
case "digitar":
    for c in a[2] {
        let u = Array(String(c).utf16)
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
            e?.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u); post(e)
        }
        usleep(35_000)
    }
case "tecla":
    for down in [true, false] { post(CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(a[2])!, keyDown: down)) }
default:
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    for w in list { print(w["kCGWindowOwnerName"] ?? "", "|", w["kCGWindowName"] ?? "", "|", w["kCGWindowBounds"] ?? "") }
    print(NSScreen.screens.map { "\($0.frame) x\($0.backingScaleFactor)" }, "acessibilidade", AXIsProcessTrusted(), "tela", CGPreflightScreenCaptureAccess())
}
