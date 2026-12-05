/* ===== ENVÍOS Y LOGÍSTICA ===== */
const TZN='America/Argentina/Buenos_Aires',DN=['Domingo','Lunes','Martes','Miércoles','Jueves','Viernes','Sábado'];
const schedDef=(a,b)=>{const o={};for(let i=0;i<7;i++)o[i]={on:i>0&&i<6,from:a,to:b};return o};
const SHD=()=>({cfg:0,delivery:true,pickup:true,origin:{addr:'',lat:null,lng:null},mode:'zone',zD:[],zL:[],zones:[],prepMin:30,deliveryMin:60,pickupMin:30,days:schedDef('09:00','18:00'),store:{mode:'auto',days:schedDef('09:00','20:00')},msgs:{enroute:'¡Hola {nombre}! 🛵 Tu pedido {pedido} de {negocio} ya está en camino. Te lo lleva {repartidor}. ¡Gracias por tu compra!',done:'¡Hola {nombre}! ✅ Tu pedido {pedido} fue entregado con éxito. ¡Gracias por elegir {negocio}! 💜',notfound:'Hola {nombre}, no pudimos encontrar la dirección de tu pedido {pedido}. ¿Podés confirmarnos la dirección o darnos una referencia? Gracias, {negocio}.',absent:'Hola {nombre}, pasamos por tu domicilio con el pedido {pedido} y no había nadie. ¿Cuándo podemos volver a intentarlo? Gracias, {negocio}.'}});
function SH(){const b=db.biz;if(!b.ship||typeof b.ship!=='object')b.ship={};const d=SHD(),s=b.ship;for(const k in d)if(s[k]===undefined||s[k]===null&&k!=='cfg')s[k]=d[k];for(const k of['origin','store','msgs','days'])if(typeof s[k]!=='object'||!s[k])s[k]=d[k];if(!s.store.days)s.store.days=d.store.days;s.zones=s.mode==='dist'?s.zD:s.zL;return s}
/* tiempo (Argentina = UTC-3 fijo, sin horario de verano) */
const AR=d=>{const p=new Intl.DateTimeFormat('en-CA',{timeZone:TZN,year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',weekday:'short',hourCycle:'h23'}).formatToParts(d||new Date()).reduce((o,x)=>(o[x.type]=x.value,o),{});return{y:+p.year,m:+p.month,d:+p.day,h:+p.hour,mi:+p.minute,w:['Sun','Mon','Tue','Wed','Thu','Fri','Sat'].indexOf(p.weekday)}};
const hm=s=>{const [h,m]=String(s||'0:0').split(':').map(Number);return(h||0)*60+(m||0)};
const arDate=(y,m,d,mins)=>new Date(Date.UTC(y,m-1,d,0,0)+(mins+180)*60000);
function inSched(days,when){const t=AR(when),c=days&&days[t.w],cur=t.h*60+t.mi;return !!(c&&c.on&&cur>=hm(c.from)&&cur<hm(c.to))}
function nextWin(days,when){const t=AR(when),cur=t.h*60+t.mi;for(let k=0;k<8;k++){const dt=new Date(Date.UTC(t.y,t.m-1,t.d+k)),w=(t.w+k)%7,c=days&&days[w];if(!c||!c.on)continue;const st=hm(c.from);if(k===0&&cur>=st)continue;return arDate(dt.getUTCFullYear(),dt.getUTCMonth()+1,dt.getUTCDate(),st)}return null}
function fmtNext(d){const t=AR(d),n=AR(),df=Math.round((Date.UTC(t.y,t.m-1,t.d)-Date.UTC(n.y,n.m-1,n.d))/864e5),hh=String(t.h).padStart(2,'0')+':'+String(t.mi).padStart(2,'0');return(df<=0?'hoy':df===1?'mañana':'el '+DN[t.w].toLowerCase())+' a las '+hh}
function storeState(when){if(!can('horario'))return{open:true};const s=SH().store;if(s.mode==='open')return{open:true,manual:true};if(s.mode==='closed')return{open:false,manual:true,next:null};if(inSched(s.days,when))return{open:true};return{open:false,next:nextWin(s.days,when)}}
function storeOk(say){const s=storeState();if(!s.open&&say)toast('Tienda cerrada'+(s.next?'. Abrimos '+fmtNext(s.next)+'.':'.'));return s.open}
function closedBanner(){const s=storeState();if(s.open)return'';return`<div class="cls" role="status"><b>🔒 Tienda cerrada</b><span>Podés mirar los productos, pero por ahora no se puede comprar.${s.next?' Abrimos <b>'+fmtNext(s.next)+'</b>.':''}</span></div>`}
let _lastOpen=null;setInterval(()=>{try{const o=storeState().open;if(_lastOpen!==null&&o!==_lastOpen&&!_ovOpen&&location.hash!=='#admin'&&location.hash!=='#ver'&&$('#app'))render();_lastOpen=o}catch(e){}},20000);
/* geografía */
const nm=s=>String(s||'').normalize('NFD').replace(/[̀-ͯ]/g,'').toLowerCase().replace(/[^a-z0-9 ]/g,' ').replace(/\s+/g,' ').trim();
const hav=(a,b)=>{const R=6371000,r=x=>x*Math.PI/180,dl=r(b.lat-a.lat),dg=r(b.lng-a.lng),x=Math.sin(dl/2)**2+Math.cos(r(a.lat))*Math.cos(r(b.lat))*Math.sin(dg/2)**2;return 2*R*Math.asin(Math.sqrt(x))};
const GKEY='rogi_geo_v1',gcache=(()=>{try{return JSON.parse(localStorage.getItem(GKEY)||'{}')}catch(e){return{}}})();
const DEMOLOC={'virrey del pino':[-34.871,-58.636],'gonzalez catan':[-34.775,-58.652],'laferrere':[-34.748,-58.592],'san justo':[-34.680,-58.562],'casanova':[-34.700,-58.617],'ramos mejia':[-34.642,-58.563],'moron':[-34.651,-58.619],'merlo':[-34.665,-58.727],'isidro casanova':[-34.705,-58.589]};
function demoGeo(a){const l=nm(a.lo),k=Object.keys(DEMOLOC).find(x=>l===x||(l.length>=4&&((' '+l+' ').includes(' '+x+' ')||(' '+x+' ').includes(' '+l+' '))));if(!k)return{ok:false,err:'notfound'};const L=DEMOLOC[k],ex=nm(a.ca).length>=3&&/\d/.test(a.nu);if(!ex)return{ok:true,lat:L[0],lng:L[1],prec:'loc',label:a.lo};let h=0;for(const c of nm(a.ca))h=(h*31+c.charCodeAt(0))%997;const n=parseInt(a.nu,10)||0;return{ok:true,prec:'exact',lat:L[0]+((h%41)-20)*.00022+(n%50)*.00004,lng:L[1]+(((h>>3)%41)-20)*.00022+(n%40)*.00004,label:a.ca+' '+a.nu+', '+a.lo}}
async function nfetch(u){const c=new AbortController(),t=setTimeout(()=>c.abort(),5000);try{const r=await fetch(u,{signal:c.signal,headers:{Accept:'application/json'}});if(!r.ok)return null;return await r.json()}catch(e){return null}finally{clearTimeout(t)}}
async function nomi(a){const B='https://nominatim.openstreetmap.org/search?format=jsonv2&limit=1&countrycodes=ar&accept-language=es&q=',pr=(nm(a.pr).replace(/^provincia de /,'')||'buenos aires');const T=[[a.ca+' '+a.nu+', '+a.lo+', '+pr+', Argentina','exact'],[a.ca+', '+a.lo+', '+pr+', Argentina','street'],[a.lo+', '+pr+', Argentina','loc']];let svc=false;for(const[q,prec]of T){const j=await nfetch(B+encodeURIComponent(q));if(j===null){svc=true;continue}if(j.length){const kw=nm(a.lo).split(' ').sort((x,y)=>y.length-x.length)[0]||'';if(!kw||nm(j[0].display_name).includes(kw))return{ok:true,lat:+j[0].lat,lng:+j[0].lon,prec,label:j[0].display_name}}}return{ok:false,err:svc?'servicio':'notfound'}}
async function geocode(a){const key=nm([a.ca,a.nu,a.lo,a.pr].join(' '));if(gcache[key]&&gcache[key].ok)return gcache[key];const r=PN_DEMO?demoGeo(a):await nomi(a);if(r&&r.ok){gcache[key]=r;try{localStorage.setItem(GKEY,JSON.stringify(gcache))}catch(e){}}return r}
async function routeM(o,d){const h=hav(o,d);if(PN_DEMO)return{m:Math.round(h*1.3),approx:false};try{const c=new AbortController();setTimeout(()=>c.abort(),6000);const r=await fetch('https://router.project-osrm.org/route/v1/driving/'+o.lng+','+o.lat+';'+d.lng+','+d.lat+'?overview=false',{signal:c.signal}),j=await r.json();if(j.routes&&j.routes[0])return{m:Math.round(j.routes[0].distance),approx:false}}catch(e){}return{m:Math.round(h*1.35),approx:true}}
const mapUrl=q=>'https://maps.google.com/maps?q='+encodeURIComponent(q)+'&z=16&output=embed',goUrl=q=>'https://www.google.com/maps/dir/?api=1&destination='+encodeURIComponent(q)+'&travelmode=driving';
const lev=(a,b)=>{const m=a.length,n=b.length,d=Array.from({length:m+1},(_,i)=>[i,...Array(n).fill(0)]);for(let j=1;j<=n;j++)d[0][j]=j;for(let i=1;i<=m;i++)for(let j=1;j<=n;j++)d[i][j]=Math.min(d[i-1][j]+1,d[i][j-1]+1,d[i-1][j-1]+(a[i-1]===b[j-1]?0:1));return d[m][n]};
function locScore(zn,loc){const a=nm(zn),b=nm(loc);if(!a||!b)return 0;if(a===b)return 4;const wa=' '+a+' ',wb=' '+b+' ';if(Math.min(a.length,b.length)>=4&&(wb.includes(wa)||wa.includes(wb)))return 3;if(Math.min(a.length,b.length)>=6&&lev(a,b)<=(Math.max(a.length,b.length)>=10?2:1))return 2;return 0}
function zoneFor(S,loc,cua){if(S.mode==='dist')return S.zones.find(z=>z.on&&cua>=+z.from&&cua<=+z.to)||null;let best=null,bs=0;S.zones.forEach(z=>{if(!z.on)return;const sc=locScore(z.name,loc);if(sc>bs){bs=sc;best=z}});return best}
/* cotización en el checkout */
let CQ={key:'',st:'idle'},_cqt=0;
const ckAddr=()=>{const g=i=>String(ckd[i]||'').trim(),a={ca:g('ca'),nu:g('nu'),lo:g('lo'),pr:g('pr')};a.ok=!!(a.ca&&a.nu&&a.lo&&a.pr);return a};
function ckin(id,v){ckd[id]=v;if(['ca','nu','pd','lo','pr','ec'].includes(id)){ckd.di=[ckd.ca,ckd.nu,ckd.pd].filter(Boolean).join(' ');if(['ca','nu','lo','pr'].includes(id)){CQ={key:'',st:'idle'};paintQ(true)}clearTimeout(_cqt);_cqt=setTimeout(ckQuote,1400)}}
async function ckQuote(){const S=SH();if(dlv!=='envio'||!S.delivery||!can('envios'))return;if(!S.zones.length){CQ={key:'',st:'legacy'};return paintQ()}const a=ckAddr();if(!a.ok){CQ={key:'',st:'idle'};return paintQ()}
const key=nm([a.ca,a.nu,a.lo,a.pr].join('|'))+'|'+S.mode+'|'+JSON.stringify(S.zones.map(z=>[z.id,z.price,z.on,z.from,z.to,z.name,z.eta])),o=S.origin;if(CQ.key===key&&CQ.st!=='loading')return;
if(S.mode==='zone'){const z=zoneFor(S,a.lo,null);if(!z){CQ={key,st:'nocov'};return paintQ()}
CQ={key,st:'ok',cost:+z.price||0,eta:z.eta,zone:z.name,lat:null,lng:null,m:null,cua:null,approx:false};const me=CQ;me.gp=geocode(a).then(g=>{if(g&&g.ok){me.lat=g.lat;me.lng=g.lng}}).catch(()=>{});return paintQ()}
CQ={key,st:'loading'};paintQ();const g=await geocode(a);if(CQ.key!==key)return;
if(!g.ok||o.lat==null){CQ={key,st:'manual'};return paintQ()}
const r=await routeM(o,g);if(CQ.key!==key)return;const m=r.m,cua=Math.max(1,Math.ceil(m/100)),z=zoneFor(S,a.lo,cua);
if(!z){CQ={key,st:'nocov',cua,m};return paintQ()}
CQ={key,st:'ok',cost:+z.price||0,eta:z.eta,zone:z.name,lat:g.lat,lng:g.lng,m,cua,approx:r.approx||g.prec!=='exact'};paintQ()}
const pickLo=n=>{ckd.lo=n;const e=$('#ck_lo');if(e)e.value=n;CQ={key:'',st:'idle'};ckQuote()};
const shipAmt=()=>dlv==='envio'&&CQ.st==='ok'?CQ.cost:0;
const ctot=()=>{const t=tot(),sh=shipAmt();return{...t,prod:t.total,ship:sh,total:t.total+sh}};
function qBox(){const S=SH(),c=CQ;if(dlv!=='envio')return'';
if(c.st==='legacy')return`<div class="ibn">${I('truck',26)}<span>El costo del envío de tu pedido y el tiempo de despacho los coordinarás vía WhatsApp con la logística del local.</span></div>`;
if(c.st==='idle')return`<div class="ibn">${I('pin',26)}<span>Escribí tu dirección y calculamos el costo del envío automáticamente.</span></div>`;
if(c.st==='loading')return`<div class="ibn"><span class="spin"></span><span>Verificando tu dirección…</span></div>`;
if(c.st==='ok')return`<div class="ibn ok">${I('check',26)}<span><b>¡Llegamos a tu zona${c.zone?' ('+esc(c.zone)+')':''}!</b><br>Costo de envío: <b>${$$(c.cost)}</b>${c.cua?' · ~'+c.cua+' cuadras':''}${can('contador')?'<br>Tiempo estimado: '+fmtMin(etaMin('envio')):''}${c.approx?'<br><small>Distancia aproximada.</small>':''}</span></div>`;
if(c.st==='nocov'){const L=S.mode==='zone'?S.zL.filter(z=>z.on&&z.name):[];return`<div class="ibn bad">${I('pin',26)}<span><b>Fuera de la zona de cobertura</b><br>${S.mode==='zone'?'No encontramos "'+esc(ckd.lo||'')+'" entre las localidades con envío. Si está mal escrita, elegí la tuya:':'Todavía no llegamos a esa dirección'+(c.cua?' (~'+c.cua+' cuadras)':'')+'. Podés elegir <b>retiro por el local</b>.'}</span></div>${L.length?`<div class="chp">${L.map(z=>`<button type="button" data-n="${esc(z.name)}" onclick="pickLo(this.dataset.n)">${esc(z.name)}</button>`).join('')}</div>`:''}`}
return`<div class="ibn">${I('truck',26)}<span><b>Envío a coordinar</b><br>No pudimos calcular el costo automáticamente, pero podés continuar: coordinamos el envío con vos por WhatsApp.</span></div>`}
function paintQ(soft){const q=$('#shq');if(q)q.innerHTML=qBox();const s=$('#cksum');if(s){const o=s.open,n=document.createElement('div');n.innerHTML=ckSum();const e=n.firstElementChild;e.open=o;s.replaceWith(e)}}
/* tiempos y contador regresivo */
const CDK='rogi_cd_v1';
function cdRef(){let o={};try{o=JSON.parse(localStorage.getItem(CDK)||'{}')}catch(e){}if(!o.t){o={t:Date.now()};try{localStorage.setItem(CDK,JSON.stringify(o))}catch(e){}}return o.t}
function cdClear(){try{localStorage.removeItem(CDK)}catch(e){}}
function etaMin(mode){const S=SH();if(mode==='envio'){const z=CQ.st==='ok'&&CQ.eta!==''&&CQ.eta!=null?+CQ.eta:+S.deliveryMin;return(+S.prepMin||0)+(z||0)}return+S.pickupMin||0}
function cdDeadline(mode,ref){const S=SH();let st=new Date(ref);if(mode==='envio'&&!inSched(S.days,st)){const nx=nextWin(S.days,st);if(nx)st=nx}return st.getTime()+etaMin(mode)*6e4}
function cdTxt(mode,ref){const left=cdDeadline(mode,ref)-Date.now();if(left<=0)return null;const s=Math.floor(left/1000);return[Math.floor(s/3600),Math.floor(s%3600/60),s%60].map(x=>String(x).padStart(2,'0')).join(':')}
function fmtMin(m){m=+m||0;if(m<60)return m+' min';const h=Math.floor(m/60),r=m%60;return h+' h'+(r?' '+r+' min':'')}
function cdTick(){document.querySelectorAll('[data-cd]').forEach(e=>{const t=cdTxt(e.dataset.cd,+e.dataset.ref||cdRef());e.textContent=t||'Tiempo estimado alcanzado';e.classList.toggle('done',!t)})}
setInterval(cdTick,1000);
const cdSpan=(mode,ref)=>!can('contador')?'':`<span class="cdn" data-cd="${mode}" data-ref="${ref||cdRef()}">--:--:--</span>`;
/* checkout: paso 1, validación y resumen */
function ckS1(){const S=SH();const dOn=S.delivery&&can('envios'),pOn=S.pickup;if(dlv==='envio'&&!dOn)dlv='retiro';if(dlv==='retiro'&&!pOn&&dOn)dlv='envio';if(ckd.pr==null)ckd.pr='Buenos Aires';
const f=(id,l,ty,ic,ac,ex)=>`<label class="fld">${I(ic,20)}<input id="ck_${id}" type="${ty}" placeholder="${l}" aria-label="${l}" autocomplete="${ac}" ${ex||''} value="${esc(ckd[id]||'')}" oninput="ckin('${id}',this.value)" onchange="ckin('${id}',this.value);if(dlv==='envio'){clearTimeout(_cqt);ckQuote()}"></label>`,env=dlv==='envio',mn=minShip(),t=tot(),low=env&&mn>0&&t.total<mn,st=storeState(),ref=cdRef();
const dopt=(k,on,ic,tt,sub,en)=>`<label class="dopt ${on?'on':''}"><input class="sr" type="radio" name="dl" ${on?'checked':''} onchange="dlv='${k}';ckRender()"><i class="rdo"></i>${I(ic,30)}<span><b>${tt}</b><small>${sub}</small>${can('contador')?`<small class="cdl2">⏱ ${cdSpan(k,ref)}</small>`:''}</span></label>`;
const opts=(dOn?dopt('envio',env,'truck','Entrega a domicilio','Recibí tu pedido en tu casa'):'')+(pOn?dopt('retiro',!env,'store','Retiro por el local',esc(db.biz.dir||'')):'');
return `<h1 class="ckh">Finalizar compra</h1><p class="cks">Completá tus datos para procesar tu pedido.</p>
${!st.open?`<div class="ibn bad">${I('lock',26)}<span><b>Tienda cerrada</b><br>Por ahora no se puede finalizar la compra.${st.next?' Abrimos <b>'+fmtNext(st.next)+'</b>.':''}</span></div>`:''}
<section class="ckc"><div class="ckt">${I('user',24)}Tus datos</div><div class="g2">${f('n','Nombre *','text','user','given-name')}${f('a','Apellido *','text','user','family-name')}${f('em','Email *','email','mail','email')}${f('te','Teléfono *','tel','phone','tel')}</div></section>
<section class="ckc"><div class="ckt">${I('truck',24)}Entrega</div>${opts?`<div class="${dOn&&pOn?'g2 ':''}dl">${opts}</div><p class="mnl">Los tiempos son estimados, no garantías de entrega.</p>`:`<div class="ibn bad">${I('truck',26)}<span>El negocio no tiene modalidades de entrega habilitadas por el momento. Escribinos por WhatsApp.</span></div>`}
${env?`${mn>0?`<p class="mnl ${low?'bad':''}">Compra mínima para envíos: ${$$(mn)}${low?' · te faltan '+$$(mn-t.total):''}</p>`:''}<div class="g2">${f('ca','Calle *','text','pin','address-line1')}${f('nu','Número *','text','pin','off','inputmode="numeric"')}${f('lo','Localidad *','text','pin','address-level2','')}${f('pr','Provincia *','text','pin','address-level1')}${f('ec','Entre calles','text','pin','off')}${f('pd','Piso / Depto (opcional)','text','pin','off')}</div><div id="shq">${qBox()}</div>`:(pOn?`<div class="ibn">${I('pin',28)}<span><b>Retirá tu pedido por el local:</b><br>${esc(db.biz.dir||'')}<br>El horario de retiro lo coordinás por WhatsApp con el local.</span></div>`:'')}
<div class="ckt sm">${I('doc',20)}<span><b>Información adicional</b> (opcional)</span></div><label class="fld"><input id="ck_ad" placeholder="Ej: indicaciones, referencias, etc." aria-label="Información adicional" value="${esc(ckd.ad||'')}" oninput="ckd.ad=this.value"></label></section>
${ckSum()}<button class="cbtn" onclick="ckNext1()" ${!st.open||!opts?'disabled':''}>Continuar al pago ${I('arrow',22)}</button>`}
function ckValid(){const g=i=>String(ckd[i]||'').trim(),env=dlv==='envio',S=SH();if(!storeOk(1))return false;
if(!g('n')||!g('a')||!g('te')||!/\S+@\S+\.\S+/.test(g('em'))){toast('Completá nombre, apellido, email válido y teléfono.');return false}
if(env){if(!S.delivery||!can('envios')){toast('Los envíos a domicilio están desactivados. Elegí retiro por el local.');return false}
if(!g('ca')||!g('nu')||!g('lo')||!g('pr')){toast('Completá calle, número, localidad y provincia.');return false}
const t=tot(),mn=minShip();if(mn>0&&t.total<mn){toast('La compra mínima para envíos es de '+$$(mn)+'. Agregá más productos o elegí retiro por el local.');return false}
if(S.zones.length&&CQ.st!=='ok'&&CQ.st!=='manual'){if(CQ.st==='idle')ckQuote();toast(CQ.st==='nocov'?'Esa dirección está fuera de la zona de cobertura. Elegí tu localidad de la lista o retiro por el local.':'Estamos verificando tu dirección. Probá de nuevo en un segundo.');return false}}
else if(!S.pickup){toast('El retiro por el local no está disponible.');return false}return true}
function ckSum(){const t=ctot(),n=lines().reduce((a,c)=>a+c.qty,0),des=t.sub-t.prod,env=dlv==='envio',shipRow=!env?'Sin costo (retiro)':CQ.st==='ok'?$$(CQ.cost):(CQ.st==='legacy'||CQ.st==='manual')?'A coordinar por WhatsApp':'A calcular',ref=cdRef();
return `<details class="ckc rs" id="cksum" open><summary><span class="ckt">${I('cart',24)}Resumen de tu pedido</span><span class="cnt">${n} artículo${n>1?'s':''}</span></summary>${lines().map(c=>`<div class="ri"><div class="th">${ph(c.p)}</div><div class="rm"><b>${c.qty}× ${esc(c.p.name)}</b>${vl(c.color,c.talle)?`<span>${esc(vl(c.color,c.talle))}</span>`:''}</div><div class="rp"><b>${$$(c.p.price*c.qty)}</b></div></div>`).join('')}<div class="rr">${I('tag',20)}<span>Descuentos</span><b class="gr">-${$$(des)}</b></div><div class="rr">${I('cart',20)}<span>Subtotal de productos</span><b>${$$(t.prod)}</b></div><div class="rr">${I('truck',20)}<span>Envío</span><b>${shipRow}</b></div>${can('contador')?`<div class="rr">${I('clock',20)}<span>Tiempo estimado</span><b>${cdSpan(env?'envio':'retiro',ref)}</b></div>`:''}<div class="tot"><span>Total a pagar</span><b>${$$(t.total)}</b></div></details>`}

/* ===== variantes: color → talle → stock ===== */
const vl=(c,t)=>[c,t].filter(Boolean).join(' · ');
const cOf=p=>{const o=[];vs(p).forEach(v=>{if(v.c&&!o.includes(v.c))o.push(v.c)});return o};
const zOf=(p,c)=>vs(p).filter(v=>v.c===c&&v.t);
const rowOf=(p,c,t)=>vs(p).find(v=>v.c===(c||'')&&(v.t||'')===(t||''));
const cStock=(p,c)=>vs(p).filter(v=>v.c===c).reduce((a,v)=>a+(+v.s||0),0);
const stk=p=>vs(p).length?vs(p).reduce((a,v)=>a+(+v.s||0),0):(+p.stock||0);
const sold=p=>stk(p)<1;
