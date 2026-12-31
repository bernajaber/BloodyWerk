import Cocoa
// Uso: entrada clicar X Y | mover X Y | digitar TEXTO | tecla CODIGO | janelas
let a = CommandLine.arguments
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, n as CFString, &v); return v }
func words(_ e: AXUIElement) -> String { ["AXTitle", "AXDescription", "AXValue"].compactMap { attr(e, $0) as? String }.joined(separator: " / ") }
func frame(_ e: AXUIElement) -> CGRect {
    var p = CGPoint.zero, s = CGSize.zero
    if let v = attr(e, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
    if let v = attr(e, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &s) }
    return CGRect(origin: p, size: s)
}
var seen = 0
func walk(_ e: AXUIElement, _ depth: Int, _ visit: (AXUIElement, Int) -> Bool) -> Bool {
    seen += 1
    if depth > 40 || seen > 6000 { return false }
    if visit(e, depth) { return true }
    for c in (attr(e, "AXChildren") as? [AXUIElement]) ?? [] { if walk(c, depth + 1, visit) { return true } }
    return false
}
func apps(_ name: String) -> [AXUIElement] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    var pids: [pid_t] = []
    for w in list where (w["kCGWindowOwnerName"] as? String ?? "").contains(name) { let p = w["kCGWindowOwnerPID"] as! pid_t; if !pids.contains(p) { pids.append(p) } }
    return pids.map { p in let e = AXUIElementCreateApplication(p); AXUIElementSetAttributeValue(e, "AXManualAccessibility" as CFString, kCFBooleanTrue); AXUIElementSetAttributeValue(e, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue); return e }
}
func find(_ app: String, _ text: String) -> CGPoint? {
    var best: CGPoint?
    for e in apps(app) { seen = 0; _ = walk(e, 0) { n, _ in
        let f = frame(n)
        if words(n).contains(text) && f.minY > 30 && f.width > 4 && f.width < 400 && f.height < 90 { best = CGPoint(x: f.midX, y: f.midY) }
        return false } }
    return best
}
func post(_ e: CGEvent?) { e?.post(tap: .cghidEventTap); usleep(20_000) }
switch a[1] {
case "tela":
    let d = CGMainDisplayID()
    let all = (CGDisplayCopyAllDisplayModes(d, [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary) as? [CGDisplayMode] ?? [])
    print(all.map { "\($0.width)x\($0.height)/\($0.pixelWidth)" })
    let pick = all.filter { $0.width <= 1920 && $0.width >= 1280 }.max { ($0.pixelWidth, $0.width) < ($1.pixelWidth, $1.width) }
    if let m = pick { print("escolhida", m.width, m.height, m.pixelWidth, { () -> Int32 in var c: CGDisplayConfigRef?; CGBeginDisplayConfiguration(&c); CGConfigureDisplayWithDisplayMode(c, d, m, nil); return CGCompleteDisplayConfiguration(c, .permanently).rawValue }()); sleep(3) }
case "arvore":
    for e in apps(a[2]) { seen = 0; _ = walk(e, 0) { n, d in let t = words(n); if !t.isEmpty { print(String(repeating: " ", count: d), attr(n, "AXRole") as? String ?? "", String(t.prefix(70)), frame(n)) }; return false } }
case "clicar", "mover", "clicar_em", "mover_em":
    var p = CGPoint.zero
    if a[1].hasSuffix("_em") {
        guard let q = find(a[2], a[3]) else { print("não achei", a[3]); exit(3) }
        p = q; print("achei", a[3], q)
    } else { p = CGPoint(x: Double(a[2])!, y: Double(a[3])!) }
    let from = CGEvent(source: nil)!.location
    for i in 1...20 {
        let t = Double(i) / 20
        post(CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: from.x + (p.x - from.x) * t, y: from.y + (p.y - from.y) * t), mouseButton: .left))
    }
    if a[1].hasPrefix("clicar") {
        post(CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: p, mouseButton: .left)); usleep(60_000)
        post(CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: p, mouseButton: .left))
    }
case "rolar":
    for _ in 0..<abs(Int(a[2])!) { post(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(a[2])! < 0 ? -12 : 12, wheel2: 0, wheel3: 0)) }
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
