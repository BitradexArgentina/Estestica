import re
s=open('/home/claude/v16/index.html',encoding='utf8').read()
mock=open('/home/claude/mock9.js',encoding='utf8').read()
d=s.replace("const PN_DEMO=false;","const PN_DEMO=true;",1).replace("const POLL_MS=15000;","const POLL_MS=3000;",1)
assert "mockSb()" not in d
d=d.replace("const sb=supabase.createClient(SB_URL,SB_KEY);",mock+"\nconst sb=mockSb();",1)
d=re.sub(r'<script src="https://cdn\.jsdelivr\.net/npm/@supabase/[^"]*"></script>','',d)
old=open('/mnt/user-data/outputs/demo/index.html',encoding='utf8').read()
x=old.index('<div style="background:#3b1d4f');y=old.index('<div id="app"></div>')
d=d.replace('<div id="app"></div>',old[x:y]+'<div id="app"></div>',1)
d=re.sub(r'(?: · Repartidor: usuario <b>repartidor1</b>, clave <b>repartidor1</b>)+',' · Repartidor: usuario <b>repartidor1</b>, clave <b>repartidor1</b>',d)
d=d if 'Repartidor: usuario' in d else d.replace('Simular pedido entrante</a>','Simular pedido entrante</a> · Repartidor: usuario <b>repartidor1</b>, clave <b>repartidor1</b>',1)
open('/home/claude/demo16.html','w',encoding='utf8').write(d)
# syntax check
import subprocess,json
scripts=re.findall(r'<script[^>]*>(.*?)</script>',d,re.S)
for i,sc in enumerate(scripts):
    open(f'/tmp/sc{i}.js','w',encoding='utf8').write(sc)
    r=subprocess.run(['node','-e',f"new Function(require('fs').readFileSync('/tmp/sc{i}.js','utf8'))"],capture_output=True,text=True)
    print(i,len(sc),'OK' if r.returncode==0 else r.stderr[:600])

import shutil;shutil.copy('/home/claude/demo16.html','/mnt/user-data/outputs/demo/index.html')
