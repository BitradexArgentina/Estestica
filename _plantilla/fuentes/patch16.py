import re,sys
src=open('/home/claude/v15/index.html',encoding='utf8').read()
def rep(a,b,cnt=1):
    global src
    if src.count(a)<1: print('MISSING',a[:80]);sys.exit(1)
    src=src.replace(a,b,cnt)
css=open('/home/claude/ship.css',encoding='utf8').read()
css+=open('/home/claude/cards.css',encoding='utf8').read()+open('/home/claude/ord.css',encoding='utf8').read()+open('/home/claude/ops.css',encoding='utf8').read()+open('/home/claude/save.css',encoding='utf8').read()+open('/home/claude/design.css',encoding='utf8').read()
css+=open('/home/claude/splash.css',encoding='utf8').read()
rep('</style>',css+'</style>')
import base64
_sp=open('/home/claude/splash.html',encoding='utf8').read().replace('@@LOGO2@@',base64.b64encode(open('/home/claude/lg/LOGO2.webp','rb').read()).decode())
rep('<title>Rogi Creative Store</title>','<title>Rogi Creative Store</title><meta name="theme-color" content="#12041f"><link rel="icon" type="image/png" href="favicon.png"><link rel="apple-touch-icon" href="apple-touch-icon.png"><link rel="manifest" href="manifest.webmanifest">')
rep('</style></head><body>','</style></head><body>'+_sp)

js=open('/home/claude/ship.js',encoding='utf8').read()+'\n'+open('/home/claude/ship2.js',encoding='utf8').read()+'\n'+open('/home/claude/perm.js',encoding='utf8').read()+'\n'+open('/home/claude/cards.js',encoding='utf8').read()+'\n'+open('/home/claude/km.js',encoding='utf8').read()+'\n'+open('/home/claude/push.js',encoding='utf8').read()+'\n'+open('/home/claude/ord.js',encoding='utf8').read()+'\n'+open('/home/claude/ops.js',encoding='utf8').read()+'\n'+open('/home/claude/save.js',encoding='utf8').read()+'\n'+open('/home/claude/extras.js',encoding='utf8').read()+'\n'+open('/home/claude/postv.js',encoding='utf8').read()+'\n'+open('/home/claude/design.js',encoding='utf8').read()+'\n'+open('/home/claude/backup.js',encoding='utf8').read()+'\n'
mk="$('#app').innerHTML='<p style=\"text-align:center;padding:60px"
rep(mk,js+mk)

# --- v63: orden nuevo-primero, paginado admin, avisos desplegables
rep("img:((r.media||[]).find(x=>x.t==='i')||{}).src||''});","img:((r.media||[]).find(x=>x.t==='i')||{}).src||'',sort:r.sort});")
rep("r=await sb.from('products').update(toRow({...cur,...o,media:md},db.products.indexOf(cur))).eq('id',id)","r=await sb.from('products').update((()=>{const q=toRow({...cur,...o,media:md},0);delete q.sort;return q})()).eq('id',id)")
rep("insert(toRow({...o,media:md,on:true},db.products.length))","insert(toRow({...o,media:md,on:true},topSort()))")
rep("insert(toRow({...p,name:p.name+' (copia)'},db.products.length))","insert(toRow({...p,name:p.name+' (copia)'},topSort()))")
rep("el.innerHTML=l.length?l.map(({p,i})=>","const PG=20,np=Math.max(1,Math.ceil(l.length/PG)),pk=pq+'|'+pc+'|'+ps2;if(window._pk!==pk){window._pk=pk;window._pp=0}if(!(window._pp>=0))window._pp=0;if(window._pp>=np)window._pp=np-1;const tot=l.length;l=l.slice(window._pp*PG,window._pp*PG+PG);el.innerHTML=(l.length?l.map(({p,i})=>")
rep("<p class=\"lbl\">No hay productos que coincidan.</p>'+(man?'':'')}","<p class=\"lbl\">No hay productos que coincidan.</p>')+pgr(np,tot)}")
_a=src.index("const L=window._nt||[];if(o3Dueno()&&L.length){")
_b=src.index("return h}",_a)
src=src[:_a]+r"""const L=window._nt||[];if(o3Dueno()&&L.length){const U=L.filter(x=>!x.read_at),R=L.filter(x=>x.read_at).slice(0,30),row=n=>`<div class="o3i ${n.read_at?'':'new'}"><span>${O3I[n.action]||'•'}</span><div><b>${esc(n.actor)}</b> <em>(${esc(n.actor_role)})</em> ${esc(O3A[n.action]||n.action)}<small>${fdt(n.at)}</small></div></div>`;
if(U.length)h+=`<div class="o3nt"><div class="o3h"><b>🔔 Avisos del equipo <span class="o3b">${U.length} nuevo${U.length>1?'s':''}</span></b><button class="o3rd" onclick="o3Read()">Marcar como leídos</button></div>${U.slice(0,6).map(row).join('')}</div>`;
if(R.length)h+=`<details class="o3nt o3hd" ${window._o3ho?'open':''} ontoggle="window._o3ho=this.open"><summary>🕘 Movimientos de la tienda <span class="o3b g">${R.length}</span></summary>${R.map(row).join('')}</details>`}
"""+src[_b:]
# icons
rep("const IP={","const IP={clock:'<circle cx=\"12\" cy=\"12\" r=\"9\"/><path d=\"M12 7v5l3 2\"/>',")
# tabs
T1="['Productos','Pedidos','Pagos','Negocio','Diseño','Administradores','Seguridad']"
T2="['Productos','Pedidos','Envíos','Pagos','Negocio','Diseño','Administradores','Seguridad']"
assert src.count(T1)==2
src=src.replace(T1,T2)
rep("const TABI={","const TABI={Envíos:'truck',")
rep("if(tab==='Pedidos')loadOrders();","if(tab==='Pedidos'){loadOrders();loadDl().then(()=>ordRender())}\nif(tab==='Envíos')shipTab();")
# courier session
rep("const r=await sb.rpc('is_owner');if(r.data===true){","const r=await sb.rpc('is_owner');if(r.data!==true){const rl0=await sb.rpc('my_role');if(rl0.data==='repartidor'){window._sess=s;window._role='repartidor';window._creator=false;return}}if(r.data===true){")
rep("function admin(){let ok=window._sess,pin=1;\nif(!ok){authScreen();return}","function admin(){let ok=window._sess,pin=1;\nif(!ok){authScreen();return}if(window._role==='repartidor'){courierShell();return}")
# login by username
rep("${f('em','Email','email')}${f('pw','Clave','password')}<button class=\"btn\" onclick=\"doLogin()\">","${f('em','Email o usuario','text')}${f('pw','Clave','password')}<button class=\"btn\" onclick=\"doLogin()\">")
rep("async function doLogin(){const em=$('#em').value.trim().toLowerCase();if(!okMail(em))","async function doLogin(){let em=$('#em').value.trim().toLowerCase();if(em&&!em.includes('@')&&/^[a-z0-9._-]{3,30}$/.test(em))em+='@repartidor.rogi';if(!okMail(em))")
rep("if(!window._sess){await sb.auth.signOut();return toast('Esta cuenta no es administradora de la tienda.')}admin()}","if(!window._sess){await sb.auth.signOut();return toast('Esta cuenta no tiene acceso al panel.')}admin()}")
# store closed
rep("$('#app').innerHTML=`<header>","$('#app').innerHTML=`${''}<header>")
i=src.index("function shop(){")
j=src.index("</header>",i)
src=src[:j+9]+"${closedBanner()}"+src[j+9:]
rep("function add(now){const k=sel.id+'|'+sel.color,e=cart.find(c=>c.k===k)","function add(now){if(!storeOk(1))return;const k=sel.id+'|'+sel.color,e=cart.find(c=>c.k===k)",2) if False else None
src=src.replace("function add(now){","function add(now){if(!storeOk(1))return;")
rep("function openCheckout(){if(!lines().length)return openCart();","function openCheckout(){if(!storeOk(1))return;if(!lines().length)return openCart();")
rep("function ckRender(top){const el=document.querySelector('#ov .sh.ck'),st=el&&!top?el.scrollTop:0;ov(ckHtml(),'ck');const n=document.querySelector('#ov .sh.ck');if(n)n.scrollTop=st}","function ckRender(top){const el=document.querySelector('#ov .sh.ck'),st=el&&!top?el.scrollTop:0;ov(ckHtml(),'ck');const n=document.querySelector('#ov .sh.ck');if(n)n.scrollTop=st;if(ckStep===1&&dlv==='envio')ckQuote()}")
# remove old checkout fns (keep ship versions)
for name in ['ckS1','ckValid']:
    s=src.index('function '+name+'(){')
    e=src.index('\nfunction ',s+10)
    src=src[:s]+src[e+1:]
s=src.index('function ckSum(){');e=src.index('\nfunction ',s+10);src=src[:s]+src[e+1:]
# openCart's "Finalizar" etc: ok. ckS3 fix
rep("const c=CK3,b=db.bank,t=c.t,des=t.sub-t.total,","const c=CK3,b=db.bank,t=c.t,des=t.sub-t.prod,")
rep('<div class="amt"><span class="coin">','<div class="rr" style="margin:6px 0">'+"${I('truck',20)}<span>Entrega: ${c.env?(t.ship?'Envío '+$$(t.ship):'Envío a coordinar'):'Retiro por el local'}</span></div>"+'<div class="rr" style="margin:6px 0">${I(\'clock\',20)}<span>Tiempo estimado</span><b>${cdSpan(c.env?\'envio\':\'retiro\',c.at)}</b></div><div class="amt"><span class="coin">')
# place()
rep("async function place(){if(!ckValid()){ckGo(1);return}const g=i=>String(ckd[i]||'').trim(),env=dlv==='envio',t=tot(),mn=minShip();","async function place(){if(!ckValid()){ckGo(1);return}if(dlv==='envio'&&CQ.st==='ok'&&CQ.gp)await Promise.race([CQ.gp,new Promise(r=>setTimeout(r,3500))]);const g=i=>String(ckd[i]||'').trim(),env=dlv==='envio',t=ctot(),mn=minShip(),refT=cdRef();")
rep("entrega:env?'envio':'retiro',di:g('di'),cp:g('cp'),lo:g('lo'),pr:g('pr'),ad:g('ad')}","entrega:env?'envio':'retiro',...(env?{di:[g('ca'),g('nu'),g('pd')].filter(Boolean).join(' '),ca:g('ca'),nu:g('nu'),pd:g('pd'),ec:g('ec'),lo:g('lo'),pr:g('pr'),ship:{lat:CQ.lat,lng:CQ.lng,m:CQ.m,zone:CQ.zone||'',cost:CQ.st==='ok'?CQ.cost:null,manual:CQ.st==='manual'}}:{}),ad:g('ad')}")
rep("sig=JSON.stringify([cart.map(c=>[c.k,c.qty]),pm,dlv])","sig=JSON.stringify([cart.map(c=>[c.k,c.qty]),pm,dlv,env?CQ.cost:0,env?g('ca')+g('nu')+g('lo'):''])")
rep("return toast(m.includes('SIN_STOCK')?","return toast(m.includes('TIENDA_CERRADA')?'La tienda está cerrada en este momento.':m.includes('SIN_COBERTURA')?'Esa dirección está fuera de la zona de cobertura.':m.includes('ENVIO_DESACTIVADO')?'Los envíos a domicilio están desactivados.':m.includes('RETIRO_DESACTIVADO')?'El retiro por el local no está disponible.':m.includes('DIRECCION_INVALIDA')?'No pudimos validar tu dirección. Corregila.':m.includes('SIN_STOCK')?")
rep("...(env?['A domicilio',g('di')+', '+g('lo')+' ('+g('cp')+'), '+g('pr'),'Costo y despacho: a coordinar por WhatsApp']:['Retiro por el local'])","...(env?['A domicilio',[g('ca'),g('nu')].join(' ')+(g('pd')?' ('+g('pd')+')':'')+', '+g('lo')+', '+g('pr'),...(g('ec')?['Entre calles: '+g('ec')]:[]),t.ship?'Envío: '+$$(t.ship):'Costo y despacho: a coordinar por WhatsApp']:['Retiro por el local'])")
rep("window._ord={msg,no};CK3={no,msg,t,pm,env};ckGo(3)}","window._ord={msg,no};CK3={no,msg,t,pm,env,at:refT};cdClear();ckGo(3)}")
# ordCard
a="<div class=\"lbl\">${(o.items||[]).map(i=>esc(i.q+'× '+i.n+(i.c?' ('+i.c+')':''))).join(' · ')}</div>"
rep(a,a+"${shipBlock(o)}")
rep("function ordRender(){","function ordRender(){if(document.activeElement&&document.activeElement.closest&&document.activeElement.closest('.asg')&&window._noRe)return;")
src=src.replace("PN_DEMO=false","PN_DEMO=false")

# ---- v17 edits ----
rep("function admOut(){stopWatch();","function admOut(){stopWatch();{const a=$('#oa');if(a)a.innerHTML=''}")
import re as _re
x=src.index('<div class="tb"><a class="loc"');y=src.index('<div class="hd">',x)
src=src[:x]+src[y:]
assert src.count("${f('short','Descripción corta')}")>=1
src=src.replace("${f('short','Descripción corta')}","")
assert "short:g('short')" in src
src=src.replace("short:g('short')","short:(db.products.find(x=>x.id===id)||{}).short||''")
rep("function cartSent(){cart=[];","function cartSent(){try{const n=CK3&&CK3.no;if(n)sb.rpc('confirm_order_wa',{p_no:String(n)})}catch(e){}cart=[];")
rep("select('id,no,total,customer,created_at').order('created_at',{ascending:false}).limit(20)","select('id,no,total,customer,created_at,wa_sent_at').order('created_at',{ascending:false}).limit(20)")
rep("if(_known===null){_known=new Set(r.data.map(o=>o.id));return}\nconst nw=r.data.filter(o=>!_known.has(o.id));r.data.forEach(o=>_known.add(o.id));","const sent=r.data.filter(o=>o.wa_sent_at);if(_known===null){_known=new Set(sent.map(o=>o.id));return}\nconst nw=sent.filter(o=>!_known.has(o.id));sent.forEach(o=>_known.add(o.id));")
rep("${shipBlock(o)}","${o.wa_sent_at?'':'<div class=\"lbl\" style=\"color:#fbbf24;margin-top:6px\">⏳ Todavía no envió el pedido por WhatsApp</div>'}${shipBlock(o)}")

# ---- v18: color -> talle -> stock ----
rep("const avail=(p,c)=>{const v=vs(p);if(!v.length)return p.stock;const x=v.find(y=>y.c===c);return x?x.s:0};","const avail=(p,c,t)=>{const v=vs(p);if(!v.length)return p.stock;const x=rowOf(p,c,t);return x?(+x.s||0):0};")
rep("return p?avail(p,c.color):0};","return p?avail(p,c.color,c.talle):0};")
rep("if(!keep){const f=v.find(x=>x.s>0)||v[0];sel={id,qty:1,color:f?f.c:''}}const a=avail(p,sel.color),d=disc(p);","if(!keep){const f=v.find(x=>x.s>0)||v[0];sel={id,qty:1,color:f?f.c:'',talle:f?(f.t||''):''}}const a=avail(p,sel.color,sel.talle),d=disc(p),av=sold(p);")
rep("${a<1?'Agotado':a<=3?'¡Últimas '+a+' unidades!':'Disponible ('+a+' en stock)'}","${av?'AGOTADO':a<1?'Elegí una opción disponible':a<=3?'¡Últimas '+a+' unidades!':'Disponible ('+a+' en stock)'}")
i=src.index("${v.length?`<div>${v.map(x=>`<span class=\"chip");j=src.index("</div>`:''}",i)+len("</div>`:''}")
src=src[:i]+"${v.length&&!av?`<div class=\"lbl\">Color</div><div>${cOf(p).filter(c=>cStock(p,c)>0).map(c=>`<span class=\"chip ${c===sel.color?'on':''}\" data-c=\"${esc(c)}\" onclick=\"pickC('${id}',this.dataset.c)\">${esc(c)}</span>`).join('')}</div>${zOf(p,sel.color).some(x=>x.s>0)?`<div class=\"lbl\">Talle</div><div>${zOf(p,sel.color).filter(x=>x.s>0).map(x=>`<span class=\"chip ${x.t===sel.talle?'on':''}\" data-t=\"${esc(x.t)}\" onclick=\"pickT('${id}',this.dataset.t)\">${esc(x.t)}</span>`).join('')}</div>`:''}`:''}"+src[j:]
rep("function pickC(id,c){sel.color=c;const p=db.products.find(x=>x.id===id);sel.qty=Math.min(sel.qty,Math.max(1,avail(p,c)));openP(id,1)}","function pickC(id,c){const p=db.products.find(x=>x.id===id);sel.color=c;const z=zOf(p,c).find(x=>x.s>0);sel.talle=z?z.t:'';sel.qty=Math.min(sel.qty,Math.max(1,avail(p,c,sel.talle)));openP(id,1)}\nfunction pickT(id,t){const p=db.products.find(x=>x.id===id);sel.talle=t;sel.qty=Math.min(sel.qty,Math.max(1,avail(p,sel.color,t)));openP(id,1)}")
rep("const k=sel.id+'|'+sel.color,e=cart.find(c=>c.k===k),mx=maxQ({id:sel.id,color:sel.color})","const k=sel.id+'|'+sel.color+'|'+(sel.talle||''),e=cart.find(c=>c.k===k),mx=maxQ({id:sel.id,color:sel.color,talle:sel.talle})")
rep("cart.push({k,id:sel.id,color:sel.color,qty:n})","cart.push({k,id:sel.id,color:sel.color,talle:sel.talle||'',qty:n})")
rep("${c.color?`<span class=\"cv\">${esc(c.color)}</span>`:''}","${vl(c.color,c.talle)?`<span class=\"cv\" title=\"${esc(vl(c.color,c.talle))}\">${esc(vl(c.color,c.talle))}</span>`:''}")
rep("${p.stock<1?'<div style=\"position:absolute;inset:0;background:#fffc;","${sold(p)?'<div style=\"position:absolute;inset:0;background:#fffc;")
rep("font-size:18px\">Agotado</div>","font-size:18px\">AGOTADO</div>")
rep("<span class=\"${p.stock<1?'z':''}\">Stock: ${p.stock}</span>","<span class=\"${stk(p)<1?'z':''}\">Stock: ${stk(p)}</span>")
rep("a.p.stock-b.p.stock","stk(a.p)-stk(b.p)")
rep("p_items:L.map(c=>({id:c.id,c:c.color||'',q:c.qty}))","p_items:L.map(c=>({id:c.id,c:c.color||'',t:c.talle||'',q:c.qty}))")
rep("(c.color?' ('+c.color+')':'')","(vl(c.color,c.talle)?' ('+vl(c.color,c.talle)+')':'')")
rep("esc(i.q+'× '+i.n+(i.c?' ('+i.c+')':''))","esc(i.q+'× '+i.n+(vl(i.c,i.t)?' ('+vl(i.c,i.t)+')':''))")
rep("if(!o.name||o.price<=0)return toast('Poné nombre y precio.');","if(!o.name||o.price<=0)return toast('Poné nombre y precio.');if(o.variants.length)o.stock=o.variants.reduce((a,x)=>a+x.s,0);")
# editor
i=src.index("function vrender(){");j=src.index("const cleanV=")
j=src.index("\n",j)
newed=r"""const gFrom=v=>{const g=[];(v||[]).forEach(x=>{let c=g.find(y=>y.c===x.c);if(!c){c={c:x.c,s:0,z:[]};g.push(c)}if(x.t)c.z.push({t:x.t,s:+x.s||0});else if(c.z.length)c.z.push({t:'Único',s:+x.s||0});else c.s=+x.s||0});g.forEach(c=>{if(c.z.length&&c.s){c.z.push({t:'Único',s:c.s});c.s=0}});return g};
function vrender(){const e=$('#vr');if(!e)return;if(window._v){window._g=gFrom(window._v);window._v=null}const G=window._g=window._g||[];
e.innerHTML=G.map((c,i)=>`<div class="gc"><div class="row"><input style="flex:1;margin:0" value="${esc(c.c)}" placeholder="Color (ej: Blanco)" oninput="_g[${i}].c=this.value;gtot()"><button class="ic" style="font-size:18px" aria-label="Quitar color" onclick="gdelC(${i})">✕</button></div>${c.z.length?c.z.map((z,j)=>`<div class="row gz"><input style="flex:1;margin:0" value="${esc(z.t)}" placeholder="Talle (ej: M)" oninput="_g[${i}].z[${j}].t=this.value"><input type="number" min="0" style="width:84px;margin:0" value="${z.s}" aria-label="Stock del talle" oninput="_g[${i}].z[${j}].s=+this.value||0;gtot()"><button class="ic" style="font-size:18px" aria-label="Quitar talle" onclick="gdelZ(${i},${j})">✕</button></div>`).join(''):`<label class="lbl">Stock de este color (si no tiene talles)<input type="number" min="0" value="${c.s}" oninput="_g[${i}].s=+this.value||0;gtot()"></label>`}<button class="btn s o" style="margin-top:6px" onclick="gaddZ(${i})">+ Agregar talle</button></div>`).join('')+'<p class="lbl" id="vt"></p>';gtot()}
const gsum=c=>c.z.length?c.z.reduce((a,z)=>a+(+z.s||0),0):(+c.s||0);
function gtot(){const g=$('#gs'),t=$('#vt'),G=window._g||[];if(g)g.style.display=G.length?'none':'block';if(t)t.textContent=G.length?'Stock total: '+G.reduce((a,c)=>a+gsum(c),0)+' ('+G.map(c=>(c.c||'?')+' '+gsum(c)).join(' · ')+'). Se suma solo y se descuenta cuando marcás el pedido como Pagado.':''}
function vadd(){(window._g=window._g||[]).push({c:'',s:0,z:[]});vrender()}
function gaddZ(i){const c=window._g[i];c.z.push({t:'',s:c.z.length?0:(+c.s||0)});c.s=0;vrender()}
function gdelZ(i,j){window._g[i].z.splice(j,1);vrender()}
function gdelC(i){window._g.splice(i,1);vrender()}
const cleanV=()=>{const out=[],seen=new Set();(window._g||[]).forEach(c=>{const cn=String(c.c||'').trim();if(!cn)return;const vz=c.z.filter(z=>String(z.t||'').trim());if(vz.length){vz.forEach(z=>{const tn=String(z.t||'').trim(),k=cn.toLowerCase()+'|'+tn.toLowerCase();if(!tn||seen.has(k))return;seen.add(k);out.push({c:cn,t:tn,s:Math.max(0,Math.floor(+z.s||0))})})}else{const k=cn.toLowerCase()+'|';if(seen.has(k))return;seen.add(k);out.push({c:cn,s:Math.max(0,Math.floor(c.z.length?c.z.reduce((a,z)=>a+(+z.s||0),0):(+c.s||0)))})}});return out};"""
src=src[:i]+newed+src[j:]
rep("<h3>Colores y stock</h3><p class=\"lbl\">Agregá cada color (o talle) con su stock. Se descuenta solo con cada venta.</p>","<h3>Colores, talles y stock</h3><p class=\"lbl\">Agregá cada color y, dentro de él, solo los talles que tenés con su stock (ej: Blanco: M 5, L 5). El stock se descuenta cuando marcás el pedido como Pagado. Lo que llegue a 0 desaparece de la tienda pero queda acá para reponer.</p>")
rep("window._v=(p.variants||[]).map(x=>({...x}));vrender()}","window._v=(p.variants||[]).map(x=>({...x}));window._g=null;vrender()}")
rep("window._v=(p.variants||[]).map(x=>({...x}));","window._v=(p.variants||[]).map(x=>({...x}));") if False else None
rep("colors:(p.variants||[]).map(v=>v.c).join(',')","colors:[...new Set((p.variants||[]).map(v=>v.c))].join(',')")

# ---- v19: scroll, botón superior, permisos, mensajes ----
_k='<div class="sh"><div class="sb"><button class="btn o s" onclick="closeOv()">← Volver a la tienda</button></div><div id="car">'
_n=src.count(_k);assert _n>=1
_i=src.rindex(_k);src=src[:_i]+'<div class="sh"><div id="car">'+src[_i+len(_k):]
rep("function openP(id,keep){const p=","function openP(id,keep){const _sc=keep?((document.querySelector('#ov .sh')||{}).scrollTop||0):0;const p=")
_i=src.rindex("`);loadCar(p)}")
src=src[:_i]+"`);loadCar(p);if(keep){const n=document.querySelector('#ov .sh');if(n)n.scrollTop=_sc}}"+src[_i+len("`);loadCar(p)}"):]
# tabs
import re as _r
src=_r.sub(r"const T=\(window\._role==='propietario'\?\[[^\]]*\]:\[[^\]]*\]\)","const T=tabsFor()",src)
src=_r.sub(r"const T=window\._role==='propietario'\?\[[^\]]*\]:\[[^\]]*\];","const T=tabsFor();",src)
assert src.count("const T=tabsFor()")==2
rep("const TABI={","const TABI={Permisos:'lock',")
rep("if(tab==='Envíos')shipTab();","if(tab==='Envíos')shipTab();\nif(tab==='Permisos')permTab();")
rep("if(tab==='Negocio')tb.innerHTML=[['name','Nombre']","if(tab==='Negocio')tb.innerHTML=[['name','Nombre']")
i=src.index("if(tab==='Negocio')tb.innerHTML=");j=src.index("\n",i)
src=src[:j]+"\nif(tab==='Negocio'&&can('mensajes'))tb.insertAdjacentHTML('beforeend',msgsHub());"+src[j:]
# cargar permisos
rep("MAX=limOf(b.data.product_limit);applyTheme(db.biz.theme)}}","MAX=limOf(b.data.product_limit);db.perms=(b.data.perms&&typeof b.data.perms==='object')?b.data.perms:{};applyTheme(db.biz.theme)}}")
rep("const r=await sb.from('settings').select('product_limit').eq('id',1).maybeSingle();","const r=await sb.from('settings').select('product_limit,perms').eq('id',1).maybeSingle();if(r.data&&r.data.perms!==undefined){const np=(r.data.perms&&typeof r.data.perms==='object')?r.data.perms:{};if(JSON.stringify(np)!==JSON.stringify(db.perms||{})){db.perms=np;if(location.hash==='#admin'&&!_ovOpen){if(!tabsFor().includes(tab))tab='Productos';admin()}}}")
# mensaje del pedido
i=src.index("const E=EM2,msg=[");j=src.index("E.tulip].join('\\n');",i)+len("E.tulip].join('\\n');")
src=src[:i]+"const msg=ordMsg({no,g,L,t,env});"+src[j:]
rep("wa('Hola Rogi! Quiero consultar por un producto personalizado')","wa(mx('c_pers',MSG_DEF.c_pers))")
src=src.replace("wa('Hola Rogi! Quiero hacer una consulta')","wa(mx('c_gen',MSG_DEF.c_gen))")
src=src.replace("wa('Hola! Consulta por: '+p.name)","wa(mx('c_prod',MSG_DEF.c_prod).replace(/\\{producto\\}/g,p.name))")
# MP
rep("<div class=\"pmw\"><label class=\"popt mpx","<div class=\"pmw\">${can('mp')?`<label class=\"popt mpx")
i=src.index("${can('mp')?`<label class=\"popt mpx");j=src.index("\n<label class=\"popt ${!mp?'on':''}\">",i)
src=src[:j]+"`:''}"+src[j:]
rep("function ckS2(){const mpOk=","function ckS2(){if(!can('mp'))pm='transfer';const mpOk=")
rep("<button class=\"cbtn\" onclick=\"place()\" ${mp&&!mpOk?'disabled':''}>","<button class=\"cbtn\" onclick=\"place()\" ${mp&&can('mp')&&!mpOk?'disabled':''}>")
# talles
rep("<button class=\"btn s o\" style=\"margin-top:6px\" onclick=\"gaddZ(${i})\">+ Agregar talle</button>","${can('talles')||c.z.length?`<button class=\"btn s o\" style=\"margin-top:6px\" onclick=\"gaddZ(${i})\">+ Agregar talle</button>`:''}")
rep("<div class=\"rr\" style=\"margin:6px 0\">${I('clock',20)}<span>Tiempo estimado</span><b>${cdSpan(c.env?'envio':'retiro',c.at)}</b></div>","${can('contador')?`<div class=\"rr\" style=\"margin:6px 0\">${I('clock',20)}<span>Tiempo estimado</span><b>${cdSpan(c.env?'envio':'retiro',c.at)}</b></div>`:''}")

# ---- v28: beneficios, barra inferior, permisos por sección ----
import re as _re
_i=src.index('<div class="strip">');_j=src.index('</div></div>',_i)+len('</div></div>')
assert 'Virrey del Pino' in src[_i:_j]
src=src[:_i]+open('/home/claude/bn2.html',encoding='utf8').read()+src[_j:]
rep("<section class=\"amx\" id=\"am\"></section>':''}","${can('stats')?'<section class=\"amx\" id=\"am\"></section>':''}':''}") if False else None
rep("<section class=\"amx\" id=\"am\"></section>':''}","'+(can('stats')?'<section class=\"amx\" id=\"am\"></section>':'')+'':''}")
rep("<button class=\"${on('pedidos')?'on':''}\" onclick=\"admTab('Pedidos')\">${I('cart',24)}<span>Pedidos</span></button>","${can('pedidos')?`<button class=\"${on('pedidos')?'on':''}\" onclick=\"admTab('Pedidos')\">${I('cart',24)}<span>Pedidos</span></button>`:''}")
rep("<button class=\"${on('stats')?'on':''}\" onclick=\"admTab('Productos','stats')\">${I('bars',24)}<span>Estadísticas</span></button>","${can('stats')?`<button class=\"${on('stats')?'on':''}\" onclick=\"admTab('Productos','stats')\">${I('bars',24)}<span>Estadísticas</span></button>`:''}")
rep("<button class=\"${on('config')?'on':''}\" onclick=\"admTab('Negocio')\">${I('gear',24)}<span>Configuración</span></button>","${can('negocio')?`<button class=\"${on('config')?'on':''}\" onclick=\"admTab('Negocio')\">${I('gear',24)}<span>Configuración</span></button>`:''}")

# ---- v29: filtros de pedidos + franja nueva ----
_i=src.index("function ordRender(){");_j=src.index("\n",_i)
_new="""function ordRender(){if(document.activeElement&&document.activeElement.closest&&document.activeElement.closest('.asg')&&window._noRe)return;const tb=$('#tb');if(tab!=='Pedidos'||!tb)return;const o=(window._ords||[]).filter(ordRecent),n={r:0,y:0,g:0};o.forEach(x=>n[OZ(x)]++);const L=o.filter(x=>OZ(x)===ordF);tb.innerHTML=(o.length?'<div class="olg">'+['r','y','g'].map(k=>`<button class="ost ${k} ${k===ordF?'on':''}" onclick="ordSet('${k}')">${OZL[k]} (${n[k]})</button>`).join('')+'</div><p class="lbl" style="margin:0 0 4px">Los pedidos se muestran 30 días y después salen del panel.</p>'+(L.length?L.map(ordCard).join(''):'<p>No hay pedidos en esta sección.</p>'):'<p>Todavía no hay pedidos.</p>')}"""
src=src[:_i]+_new+src[_j:]
_i=src.index('<section class="bn2"');_j=src.index('</section>',_i)+len('</section>')
src=src[:_i]+open('/home/claude/bn3.html',encoding='utf8').read()+src[_j:]

# ---- v30: franja con imagen, sonido ----
_i=src.index('<section class="bn2"');_j=src.index('</section>',_i)+len('</section>')
src=src[:_i]+open('/home/claude/bn4.html',encoding='utf8').read()+src[_j:]
_i=src.index("function audioCtx(){");_j=src.index("function sndToggle(){")
src=src[:_i]+open('/home/claude/snd.js',encoding='utf8').read()+"\n"+src[_j:]
rep("function alertOrder(l){chime();","function alertOrder(l){const _ok=chime();")
rep("function alertOrder(l){const _ok=chime();","function alertOrder(l){const _ok=chime();try{const _o=l[0],_c=_o.customer||{};sysNotify('🔔 Nuevo pedido '+(_o.no||''),((_c.n||'')+' '+(_c.a||'')).trim()+' · '+$$(_o.total));if(document.hidden)flashTitle('🔔 Nuevo pedido')}catch(e){}")
rep("function sndToggle(){_snd=!_snd;","function sndToggle(){_snd=!_snd;if(_snd&&'Notification' in window&&Notification.permission==='default'){try{Notification.requestPermission()}catch(e){}}")
rep("<div class=\"oab\"><button class=\"btn s\" onclick=\"goOrders()\">","<div class=\"oab\">${_snd&&!_ok?'<button class=\"btn s o\" onclick=\"chime(true)\">🔊</button>':''}<button class=\"btn s\" onclick=\"goOrders()\">")

# ---- v31: tema fijo oscuro (como el checkout) ----
_i=src.index("@media(prefers-color-scheme:dark){:root:not([data-theme=light]){");_j=src.index("\n",_i)
src=src[:_i]+":root{--bg:#14041f;--ink:#fff;--card:#201030;--mut:#cdb9ea;--ln:#3d2556;--li:#5b3d86}html:not(.x){background:radial-gradient(120% 55% at 50% 0%,color-mix(in srgb,var(--pu) 38%,#14041f) 0,#14041f 72%) #14041f}body:not(.adm){background:transparent}"+src[_j:]
rep("html{color-scheme:light dark;","html{color-scheme:dark;")
rep("if(matchMedia('(prefers-color-scheme: dark)').matches){r.removeProperty('--bg');r.removeProperty('--ln')}else{r.setProperty('--bg',t.bg);r.setProperty('--ln',t.ln)}","")

rep("<button class=\"pb2\" id=\"snd\" onclick=\"sndToggle()\">${_snd?'🔔 Sonido':'🔕 Sin sonido'}</button>","<button class=\"pb2\" id=\"snd\" onclick=\"sndToggle()\">${_snd?'🔔 Sonido':'🔕 Sin sonido'}</button>${ntfBtn()}")

rep("try{const n=CK3&&CK3.no;if(n)sb.rpc('confirm_order_wa',{p_no:String(n)})}catch(e){}","try{const n=CK3&&CK3.no;if(n)confirmWA(String(n))}catch(e){}")

# ---- v32: tarjetas, selector, ficha, favoritos ----
rep("function add(now){if(!storeOk(1))return;const k=sel.id+'|'+sel.color+'|'","function add(now,silent){if(!storeOk(1))return;const k=sel.id+'|'+sel.color+'|'")
rep("saveC();now?openCheckout():(ov(''),shop(),openCart())}","saveC();now?openCheckout():silent?(ov(''),upBadge(),toast('Agregado al carrito ✓')):(ov(''),shop(),openCart())}")
rep("onclick=\"q='';cat='${esc(c)}';shop();goCat()\">${esc(c)}</button>`","onclick=\"q='';cat='${esc(c)}';shop();goCat()\"><span class=\"cti\">${c==='Todas'?'✨':(EM[c]||'🏷️')}</span>${esc(c)}</button>`")
rep("<button class=\"ic cartb\" aria-label=\"Carrito\"","${favHdr()}<button class=\"ic cartb\" aria-label=\"Carrito\"")
_i=src.index("${pub().some(p=>disc(p)||p.label)?`<h2 id=\"off\">");_j=src.index(".map(card).join('')}</div>`:''}",_i)+len(".map(card).join('')}</div>`:''}")
src=src[:_i]+"${carSec()}"+src[_j:]
rep("<div class=\"pf\"><label class=\"pfs\">${I('search',20)}","${carAdmBtn()}<div class=\"pf\"><label class=\"pfs\">${I('search',20)}")

# ---- v33: envío base + km ----
rep("mode:'zone',zD:[]","mode:'zone',km:{base:'',perKm:'',incl:0,max:'',round:'up'},zD:[]")
rep("for(const k of['origin','store','msgs','days'])","for(const k of['origin','store','msgs','days','km'])")
rep("function shZonas(){","function shZonas0(){")
rep("function zCheck(S){const e=[]","function zCheck(S){if(S.mode==='km')return kmCheck(S);const e=[]")
rep("if(!S.zones.length){CQ={key:'',st:'legacy'}","if(S.mode!=='km'&&!S.zones.length){CQ={key:'',st:'legacy'}")
rep("JSON.stringify(S.zones.map(z=>[z.id","JSON.stringify(S.km)+JSON.stringify(S.zones.map(z=>[z.id")
rep("if(CQ.key===key&&CQ.st!=='loading')return;\nif(S.mode==='zone'){","if(CQ.key===key&&CQ.st!=='loading')return;\nif(S.mode==='km'){CQ={key,st:'loading'};paintQ();const g=await geocode(a);if(CQ.key!==key)return;if(!g.ok||o.lat==null){CQ={key,st:'manual'};return paintQ()}const r=await routeM(o,g);if(CQ.key!==key)return;const km=r.m/1000,c=kmCost(S,km);if(c==null){CQ={key,st:'nocov',km};return paintQ()}CQ={key,st:'ok',cost:c,eta:'',zone:'',lat:g.lat,lng:g.lng,m:r.m,cua:null,km,approx:r.approx||g.prec!=='exact'};return paintQ()}\nif(S.mode==='zone'){")
rep("(c.cua?' (~'+c.cua+' cuadras)':'')","(c.km!=null?' (~'+fK(c.km)+' km)':c.cua?' (~'+c.cua+' cuadras)':'')")
rep("${c.cua?' · ~'+c.cua+' cuadras':''}","${c.km!=null?' · ~'+fK(c.km)+' km':c.cua?' · ~'+c.cua+' cuadras':''}")
rep("if(S.zones.length&&CQ.st!=='ok'&&CQ.st!=='manual')","if((S.mode==='km'||S.zones.length)&&CQ.st!=='ok'&&CQ.st!=='manual')")

# externalize: imágenes grandes a archivos propios (cacheables)
import hashlib,base64,os,re,glob
os.makedirs('/home/claude/v16/img',exist_ok=True)
for f in glob.glob('/home/claude/v16/img/*'):os.remove(f)
def _ext(m):
    d=m.group(0)
    if len(d)<20000:return d
    b=base64.b64decode(d.split(',',1)[1]);h=hashlib.sha1(b).hexdigest()[:10]
    open('/home/claude/v16/img/'+h+'.webp','wb').write(b);return 'img/'+h+'.webp'
if not os.environ.get('NOEXT'):src=re.sub(r'data:image/webp;base64,[A-Za-z0-9+/=]+',_ext,src)
src=src.replace('<div class="bn4i"><img src="','<div class="bn4i"><img loading="lazy" decoding="async" src="',1)
_m=re.search(r'BANNER="(img/[0-9a-f]+\.webp)"',src);_l=re.search(r'const LOGO2="(img/[0-9a-f]+\.webp)"',src)
_pre=''.join('<link rel="preload" as="image" href="%s"%s>'%(x.group(1),' fetchpriority="high"' if x is _m else '') for x in (_l,_m) if x)
src=src.replace('<title>Rogi Creative Store</title>','<title>Rogi Creative Store</title>'+_pre,1)
os.makedirs('/home/claude/v16',exist_ok=True)
open('/home/claude/v16/index.html','w',encoding='utf8').write(src)
print('ok',len(src))
