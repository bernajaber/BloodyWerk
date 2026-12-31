# Temporary. Takes one guard away, to see whether the attack it stops works.
import re, sys
rules, view, native = ('packages/webpanel/' + n for n in ('live_rules.blood', 'live_view.blood', 'native.blood'))
def change(path, old, new):
    s = open(path).read(); assert s.count(old) == 1, (old, s.count(old)); open(path, 'w').write(s.replace(old, new))
kind = sys.argv[1]
if kind in ('media', 'policy-only'):
    change(view, 'if !live_refused(data)', 'if !false')
if kind in ('media', 'bytes-only'):
    change(rules, "; media-src werk-preview:\"", '"')
if kind == 'clipboard':
    change(rules, '  Object.defineProperty(Document.prototype, "execCommand", { value: execCommand, writable: false, configurable: false });\n', '')
    change(rules, 'return !held.writable && !held.configurable && !String(held.value).includes("[native code]");', 'return true;')
    s = open(rules).read(); s = re.sub(r'  for \(const name of \["copy".*\n', '', s); open(rules, 'w').write(s)
if kind == 'memory':
    change(rules, 'LIVE_MEMORY: u64 = 2_147_483_648', 'LIVE_MEMORY: u64 = 2_147_483_648_000')
if kind == 'leftover':
    change(view, 'if content.web != 0 { end_page(content.web) }', '')
