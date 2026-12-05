/* ===== Notificaciones push reales (aviso de pedido nuevo con el celular bloqueado) ===== */
const VAPID_PUB='BEwDAq4mUSp1IE-tA4TskMn3M49aR3nWlyxStOMBirYbnlhbSAgN0RgnHu5EPJNRr_qAOnAFsPhuzdcK-C7A2Ow';
const b64u=s=>{const p='='.repeat((4-s.length%4)%4),r=atob((s+p).replace(/-/g,'+').replace(/_/g,'/'));return Uint8Array.from([...r].map(c=>c.charCodeAt(0)))};
const _tmo=(p,ms,m)=>Promise.race([p,new Promise((_,j)=>setTimeout(()=>j(new Error(m)),ms))]);
function ntfDbg(t,bad){let d=$('#ntfdbg');if(!d){d=document.createElement('div');d.id='ntfdbg';d.style.cssText='position:fixed;left:12px;right:12px;bottom:12px;z-index:99999;background:#12121a;color:#fff;border:1px solid #ff3d8b;border-radius:14px;padding:12px 14px;font:13px/1.45 system-ui;box-shadow:0 8px 30px #000a;white-space:pre-wrap';d.onclick=()=>d.remove();document.body.appendChild(d)}d.style.borderColor=bad?'#ff5252':'#ff3d8b';d.textContent=t+(bad?'\n\n(tocá para cerrar)':'')}
async function pushEnable(silent){if(PN_DEMO){if(!silent)toast('En la tienda real, acá se registra el celular del dueño para recibir los avisos.');return false}
const L=silent?(()=>{}):ntfDbg;let step='inicio';
try{if(!('serviceWorker' in navigator)||!('PushManager' in window)||!('Notification' in window)){if(!silent)ntfDbg('Este navegador no admite notificaciones push. Abrí el panel desde Chrome (no desde el navegador interno de otra app).',1);return false}
if(Notification.permission==='default'){if(silent)return false;step='permiso';L('1/4 Pidiendo permiso…');await Notification.requestPermission()}
if(Notification.permission!=='granted'){if(!silent)ntfDbg('Los avisos están bloqueados. Activalos en los permisos del sitio del navegador.',1);return false}
step='service worker';L('2/4 Registrando el servicio de avisos…');
const reg=await _tmo(navigator.serviceWorker.register('sw.js'),15000,'no cargó sw.js');await _tmo(navigator.serviceWorker.ready,15000,'el servicio no se activó');
step='suscripción';L('3/4 Conectando con el servicio de notificaciones del celular…');
let sub=await reg.pushManager.getSubscription();
if(!sub)sub=await _tmo(reg.pushManager.subscribe({userVisibleOnly:true,applicationServerKey:b64u(VAPID_PUB)}),25000,'el celular no respondió (revisá la conexión y que Chrome tenga permiso de notificaciones)');
step='guardado';L('4/4 Guardando este celular como dueño…');
const j=sub.toJSON(),r=await sb.rpc('save_push_sub',{p_endpoint:j.endpoint,p_p256dh:j.keys.p256dh,p_auth:j.keys.auth});if(r.error)throw r.error;
const b=$('#ntf');if(b){b.textContent='🔔 Probar aviso';b.onclick=pushTest}
if(!silent){ntfDbg('✅ Avisos activados en este celular. Ahora tocá «🔔 Probar aviso».');setTimeout(()=>{const d=$('#ntfdbg');if(d)d.remove()},6000)}return true}
catch(e){console.error(e);if(!silent)ntfDbg('❌ Falló el paso «'+step+'»:\n'+String((e&&e.message)||e).slice(0,200),1);return false}}
function ntfAsk(){unlockAudio();pushEnable(false)}
{const _w=startWatch;startWatch=function(){_w.apply(this,arguments);try{pushEnable(true)}catch(e){}}}

const ntfBtn=()=>('Notification' in window&&Notification.permission==='granted'&&!PN_DEMO)?'<button class="pb2" id="ntf" onclick="pushTest()">🔔 Probar aviso</button>':('Notification' in window&&Notification.permission!=='granted')?'<button class="pb2" id="ntf" onclick="ntfAsk()">🔔 Activar avisos</button>':PN_DEMO?'<button class="pb2" id="ntf" onclick="pushTest()">🔔 Probar aviso</button>':'';
async function pushTest(){unlockAudio();if(PN_DEMO){chime(true);toast('En la tienda real te llega una notificación como esta, con sonido, aunque el celular esté bloqueado.');return}
const ok=await pushEnable(true);if(!ok){return ntfAsk()}
const r=await sb.rpc('test_push');if(r.error)return toast('No se pudo enviar la prueba: '+r.error.message);toast(r.data?'Te mandamos un aviso de prueba. Debería llegar en unos segundos 🔔':'Este celular todavía no está registrado. Tocá «Activar avisos».')}
function confirmWA(no){if(PN_DEMO){try{sb.rpc('confirm_order_wa',{p_no:no})}catch(e){}return}
try{fetch(SB_URL+'/rest/v1/rpc/confirm_order_wa',{method:'POST',keepalive:true,headers:{'Content-Type':'application/json',apikey:SB_KEY,Authorization:'Bearer '+SB_KEY},body:JSON.stringify({p_no:no})}).catch(()=>{try{sb.rpc('confirm_order_wa',{p_no:no})}catch(e){}})}catch(e){try{sb.rpc('confirm_order_wa',{p_no:no})}catch(_){}}}
