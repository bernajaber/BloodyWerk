import WebKit
import Foundation
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let guardJS = try! String(contentsOfFile: CommandLine.arguments[1])
let probeJS = try! String(contentsOfFile: CommandLine.arguments[2])
let conf = WKWebViewConfiguration()
conf.websiteDataStore = .nonPersistent()
conf.userContentController.addUserScript(WKUserScript(source: guardJS, injectionTime: .atDocumentStart, forMainFrameOnly: false))
let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), configuration: conf)
let names = ["_webProcessIdentifier", "_gpuProcessIdentifier", "_networkProcessIdentifier", "_killWebContentProcess", "_setDrawsBackground:"]
let holders: [(String, NSObject)] = [("view", web), ("pool", conf.processPool), ("store", conf.websiteDataStore), ("config", conf)]
for (label, obj) in holders { for n in names { if obj.responds(to: NSSelectorFromString(n)) { print("RESPONDS", label, n) } } }
for n in names { if WKProcessPool.self.responds(to: NSSelectorFromString(n)) { print("RESPONDS class pool", n) }; if WKWebsiteDataStore.self.responds(to: NSSelectorFromString(n)) { print("RESPONDS class store", n) } }
var count: UInt32 = 0
for cls in [WKWebView.self, WKProcessPool.self, WKWebsiteDataStore.self] as [AnyClass] {
  if let list = class_copyMethodList(cls, &count) { for i in 0..<Int(count) { let s = NSStringFromSelector(method_getName(list[i])); if s.lowercased().contains("processidentifier") { print("METHOD", cls, s) } } }
}
web.loadHTMLString("<!doctype html><meta charset=utf-8><title>Probe</title><p id=ran></p><script>document.getElementById('ran').textContent='ran'</script>", baseURL: nil)
func spin(_ s: Double) { RunLoop.current.run(until: Date(timeIntervalSinceNow: s)) }
spin(3)
func pid(_ o: NSObject, _ n: String) -> Int32 {
  let sel = NSSelectorFromString(n); guard o.responds(to: sel) else { return -1 }
  typealias F = @convention(c) (NSObject, Selector) -> Int32
  return unsafeBitCast(o.method(for: sel), to: F.self)(o, sel)
}
for (label, obj) in holders { for n in names.prefix(3) { let p = pid(obj, n); if p > 0 {
  var info = rusage_info_v0(); let r = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(p, RUSAGE_INFO_V0, $0) } }
  print("PID", label, n, p, "rusage", r, errno, "footprint", info.ri_phys_footprint, "size", MemoryLayout<rusage_info_v0>.size) } } }
web.callAsyncJavaScript(probeJS, arguments: [:], in: nil, in: .page) { r in print("PROBE", r) }
spin(5)
