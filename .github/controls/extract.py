import re,sys
s=open('packages/webpanel/live_rules.blood').read()
open(sys.argv[1],'w').write(re.search(r'LIVE_GUARD: str = r#"([\s\S]*?)"#',s).group(1))
open(sys.argv[2],'w').write(re.search(r'PROBE_SCRIPT: str = r#"([\s\S]*?)"#',s).group(1))
