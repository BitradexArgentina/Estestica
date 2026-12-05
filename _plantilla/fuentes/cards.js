/* ===== Tarjetas, selector de compra, ficha y recomendados (usa los temas: --pk --pk2 --pu --ft) ===== */
const FK='rogi_fav_v1';let FAV=new Set();try{FAV=new Set(JSON.parse(localStorage.getItem(FK)||'[]'))}catch(e){}
const HRT='<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 20.5s-7.5-4.6-9.3-9.2C1.4 7.8 3.6 4.5 7 4.5c2 0 3.5 1.1 5 3 1.5-1.9 3-3 5-3 3.4 0 5.6 3.3 4.3 6.8-1.8 4.6-9.3 9.2-9.3 9.2z"/></svg>';
const hrt=id=>`<button class="hrt${FAV.has(id)?' on':''}" data-id="${id}" aria-label="Favorito" onclick="favT('${id}',event)">${HRT}</button>`;
function favT(id,e){if(e){e.stopPropagation();e.preventDefault()}const was=FAV.has(id);was?FAV.delete(id):FAV.add(id);try{localStorage.setItem(FK,JSON.stringify([...FAV]))}catch(x){}document.querySelectorAll('.hrt[data-id="'+id+'"]').forEach(b=>b.classList.toggle('on',!was));toast(was?'Quitado de favoritos':'Guardado en favoritos ♥');if(cat==='__fav'&&!FAV.size){cat='Todas';shop();return}favNav()}
function favBtn(){return FAV.size?`<button class="fvb${cat==='__fav'?' on':''}" onclick="q='';cat='__fav';shop();goCat()">♥ Favoritos (${FAV.size})</button>`:''}
function favNav(){const nav=document.querySelector('header nav');if(!nav)return;const o=nav.querySelector('.fvb');if(o)o.remove();nav.insertAdjacentHTML('beforeend',favBtn())}
/* tarjeta del catálogo */
function card(p){const d=disc(p),so=sold(p),sv=d?p.old-p.price:0;
return `<div class="pcd" onclick="openP('${p.id}')">${so?'<div class="pso"><span>AGOTADO</span></div>':''}${p.label?`<span class="tag">${esc(p.label)}</span>`:''}${d?`<span class="tag d">-${d}%</span>`:''}${hrt(p.id)}${ph(p)}<div class="pci"><h3 class="pcn">${esc(p.name)}</h3><div class="pcr"><div class="pcp"><b>${$$(p.price)}</b>${d?`<s>${$$(p.old)}</s>`:''}</div>${d?`<span class="sv"><i>Ahorrás</i><b>${$$(sv)}</b></span>`:''}</div><button class="pcb" ${so?'disabled':''} onclick="event.stopPropagation();bsOpen('${p.id}')">${I('cart',20)}<span>${so?'Agotado':'Agregar al carrito'}</span></button></div></div>`}
/* selector de compra (talle / color / cantidad) */
function bsOpen(id){const p=db.products.find(x=>x.id===id);if(!p||sold(p))return;const v=vs(p),f=v.find(x=>x.s>0)||v[0];sel={id,qty:1,color:f?f.c:'',talle:f?(f.t||''):''};bsR()}
function bsR(){const p=db.products.find(x=>x.id===sel.id),v=vs(p),a=avail(p,sel.color,sel.talle),d=disc(p);
const cs=v.length?cOf(p).filter(c=>cStock(p,c)>0):[],zs=v.length?zOf(p,sel.color).filter(x=>x.s>0):[];
ov(`<div class="sh bs"><div class="bsh"><div class="bsi">${ph(p)}</div><div class="bst"><b>${esc(p.name)}</b><div class="bsp"><span>${$$(p.price)}</span>${d?`<s>${$$(p.old)}</s><em>-${d}%</em>`:''}</div></div></div>
${cs.length?`<div class="bsl">Color</div><div class="vchs">${cs.map(c=>`<button class="vch${c===sel.color?' on':''}" data-c="${esc(c)}" onclick="bsC(this.dataset.c)">${esc(c)}</button>`).join('')}</div>`:''}
${zs.length?`<div class="bsl">Talle</div><div class="vchs">${zs.map(x=>`<button class="vch${x.t===sel.talle?' on':''}" data-t="${esc(x.t)}" onclick="bsT(this.dataset.t)">${esc(x.t)}</button>`).join('')}</div>`:''}
<div class="bsq"><span>Cantidad</span><div class="qp"><button aria-label="Menos" onclick="bsQ(-1)">−</button><b>${sel.qty}</b><button aria-label="Más" onclick="bsQ(1)">+</button></div><small class="${a<=3?'low':''}">${a<1?'Sin stock':a<=3?'¡Últimas '+a+'!':a+' disponibles'}</small></div>
<button class="pdbuy" onclick="add(false,true)" ${a<1?'disabled':''}>${I('cart',22)}<span>Agregar al carrito</span></button></div>`)}
function bsC(c){const p=db.products.find(x=>x.id===sel.id);sel.color=c;const z=zOf(p,c).find(x=>x.s>0);sel.talle=z?z.t:'';sel.qty=Math.min(sel.qty,Math.max(1,avail(p,c,sel.talle)));bsR()}
function bsT(t){const p=db.products.find(x=>x.id===sel.id);sel.talle=t;sel.qty=Math.min(sel.qty,Math.max(1,avail(p,sel.color,t)));bsR()}
function bsQ(d){const p=db.products.find(x=>x.id===sel.id),m=Math.max(1,avail(p,sel.color,sel.talle));sel.qty=Math.min(m,Math.max(1,sel.qty+d));bsR()}
function quickAdd(id){const p=db.products.find(x=>x.id===id);if(!p||sold(p))return;if(vs(p).length)return bsOpen(id);sel={id,qty:1,color:'',talle:''};add(false,true)}
/* recomendados */
function rc(p){const d=disc(p),so=sold(p);return `<div class="rc" onclick="openP('${p.id}')">${d?`<span class="rd">-${d}%</span>`:''}${hrt(p.id)}${ph(p)}<div class="rci"><div class="rn">${esc(p.name)}</div><div class="rpr">${d?`<s>${$$(p.old)}</s>`:''}<b>${$$(p.price)}</b></div></div><button class="rb" aria-label="Agregar al carrito" ${so?'disabled':''} onclick="event.stopPropagation();quickAdd('${p.id}')">${I('cart',18)}</button></div>`}
/* ficha de producto */
const ICM='<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="9" r="6"/><path d="M8.5 14L7 21l5-3 5 3-1.5-7"/></svg>',ICS='<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><path d="M8.6 10.5l6.8-4M8.6 13.5l6.8 4"/></svg>';
function openP(id,keep){const _sc=keep?((document.querySelector('#ov .sh')||{}).scrollTop||0):0;const p=db.products.find(x=>x.id===id),v=vs(p);if(!keep){const f=v.find(x=>x.s>0)||v[0];sel={id,qty:1,color:f?f.c:'',talle:f?(f.t||''):''}}const a=avail(p,sel.color,sel.talle),d=disc(p),av=sold(p),sv=d?p.old-p.price:0;
const rel=[...pub().filter(x=>x.cat===p.cat&&x.id!==id),...pub().filter(x=>x.cat!==p.cat&&x.id!==id)].slice(0,8);
ov(`<div class="sh pdp"><div class="pcw"><div id="car">${ph(p)}</div>${hrt(id)}</div><h2 class="pdn">${esc(p.name)}</h2>${p.cat?`<span class="pdc">${I('tag',16)} ${esc(p.cat)}</span>`:''}${p.desc?`<p class="pdd">${esc(p.desc)}</p>`:''}
<div class="pdx"><div class="pdl"><b class="pd1">${$$(p.price)}</b>${d?`<div class="pdo"><s>${$$(p.old)}</s><span class="pdb">-${d}%</span></div><small class="pds">Ahorrás ${$$(sv)}</small>`:''}</div><ul class="pdf"><li>${ICM}<span>Calidad garantizada</span></li>${can('envios')?`<li>${I('truck',20)}<span>Envío a todo el país</span></li>`:''}<li>${I('card',20)}<span>Pagá como prefieras</span></li></ul></div>
<div class="pdk${av||a<1?' bad':a<=3?' low':''}">${I('check',18)}<span>${av?'AGOTADO':a<1?'Elegí una opción disponible':a<=3?'¡Últimas '+a+' unidades!':'Disponible ('+a+' en stock)'}</span></div>
${v.length&&!av?`<div class="bsl">Color</div><div class="vchs">${cOf(p).filter(c=>cStock(p,c)>0).map(c=>`<button class="vch${c===sel.color?' on':''}" data-c="${esc(c)}" onclick="pickC('${id}',this.dataset.c)">${esc(c)}</button>`).join('')}</div>${zOf(p,sel.color).some(x=>x.s>0)?`<div class="bsl">Talle</div><div class="vchs">${zOf(p,sel.color).filter(x=>x.s>0).map(x=>`<button class="vch${x.t===sel.talle?' on':''}" data-t="${esc(x.t)}" onclick="pickT('${id}',this.dataset.t)">${esc(x.t)}</button>`).join('')}</div>`:''}`:''}
<div class="pdq"><span>Cantidad:</span><div class="qp"><button aria-label="Menos" onclick="sel.qty=Math.max(1,sel.qty-1);qv()">−</button><b id="qv">${sel.qty}</b><button aria-label="Más" onclick="sel.qty=Math.min(${Math.max(a,1)},sel.qty+1);qv()">+</button></div></div>
<button class="pdbuy" onclick="add(true)" ${a<1?'disabled':''}>${I('cart',22)}<span>Comprar ahora</span><i>${I('arrow',20)}</i></button><button class="pdadd" onclick="add(false)" ${a<1?'disabled':''}>${I('cart',20)}<span>Agregar al carrito</span></button>
<div class="pdr"><a class="pdw" href="${wa(mx('c_prod',MSG_DEF.c_prod).replace(/\{producto\}/g,p.name))}">${WAI(22)}<span>Consultar por WhatsApp</span></a><button class="pdsh" onclick="shareP('${id}')">${ICS}<span>Compartir</span></button></div>
${rel.length?`<h3 class="pdh">También te puede gustar</h3><div class="rcs">${rel.map(rc).join('')}</div>`:''}<div class="sbb"><button class="btn o" style="width:100%" onclick="closeOv()">← Volver a la tienda</button></div></div>`);loadCar(p);if(keep){const n=document.querySelector('#ov .sh');if(n)n.scrollTop=_sc}}
/* ===== v37: favoritos en el encabezado, paginado de 20, carrusel de ofertas ===== */
function favHdr(){return `<button class="ic hrtb${FAV.size?' on':''}" aria-label="Favoritos" onclick="favGo()">${HRT}<b id="fc"${FAV.size?'':' hidden'}>${FAV.size}</b></button>`}
function favGo(){q='';cat=cat==='__fav'?'Todas':'__fav';shop();goCat()}
function favNav(){const b=document.querySelector('.hrtb'),c=$('#fc');if(b)b.classList.toggle('on',FAV.size>0);if(c){c.textContent=FAV.size;c.hidden=!FAV.size}}
function favBtn(){return ''}
let PG=0,_pk='';const PER=20;
function pgGo(n){PG=n;grid();goCat()}
const CHV=d=>`<svg viewBox="0 0 24 24" width="26" height="26" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${d?'M9 5l7 7-7 7':'M15 5l-7 7 7 7'}"/></svg>`;
function pager(n,pages){return `<nav class="pgr" aria-label="Páginas del catálogo">${PG>0?`<button class="pgb" onclick="pgGo(${PG-1})" aria-label="Página anterior">${CHV(0)}<span>Anterior</span></button>`:'<i></i>'}<div class="pgi"><b>Página ${PG+1} de ${pages}</b><span>${[...Array(pages)].map((_,i)=>`<em class="${i===PG?'on':''}" onclick="pgGo(${i})"></em>`).join('')}</span></div>${PG<pages-1?`<button class="pgb nx" onclick="pgGo(${PG+1})" aria-label="Página siguiente"><span>Siguiente</span>${CHV(1)}</button>`:'<i></i>'}</nav>`}
function grid(){const ws=norm(q).split(/\s+/).filter(Boolean).map(stem);let l=pub().filter(p=>(cat==='__fav'?FAV.has(p.id):(cat==='Todas'||p.cat===cat))&&ws.every(w=>norm([p.name,p.cat,p.short,p.desc,vs(p).map(v=>v.c).join(' ')].join(' ')).includes(w)));
if(sort==='lo')l.sort((a,b)=>a.price-b.price);if(sort==='hi')l.sort((a,b)=>b.price-a.price);if(sort==='new')l=[...l].reverse();
const k=cat+'|'+q+'|'+sort;if(k!==_pk){PG=0;_pk=k}const pages=Math.max(1,Math.ceil(l.length/PER));PG=Math.min(PG,pages-1);
const g=$('#g');g.innerHTML=l.slice(PG*PER,PG*PER+PER).map(card).join('')||(cat==='__fav'?'<p>Todavía no guardaste favoritos. Tocá el ♥ de un producto para sumarlo acá.</p>':`<p>No encontramos productos para “${esc(q)}”. Probá con otra palabra o escribinos por WhatsApp.</p>`);
let pr=$('#pgr');if(!pr){pr=document.createElement('div');pr.id='pgr';g.insertAdjacentElement('afterend',pr)}pr.innerHTML=pages>1?pager(l.length,pages):'';
$('#cnt').textContent=l.length+' productos';const ct=$('#ct');if(ct)ct.textContent=cat==='__fav'?'Mis favoritos':q.trim()?'Resultados para “'+q.trim()+'”':'Catálogo'}
/* carrusel */
const CZMAX=10;
function carList(){const c=db.biz.car;if(Array.isArray(c))return c.map(id=>pub().find(p=>p.id===id)).filter(Boolean).slice(0,CZMAX);return pub().filter(p=>disc(p)||p.label).slice(0,CZMAX)}
function carSec(){const L=carList();if(!L.length)return '';return `<section class="cz" aria-label="Ofertas y novedades"><h2 id="off">Ofertas y novedades</h2><div class="czv"><div class="czt" data-n="${L.length}">${L.map(p=>`<div class="czi">${card(p)}</div>`).join('')}</div></div></section>`}
let _cz=null;
function carInit(){const v=document.querySelector('.czv');if(!v){_cz=null;return}const t=v.firstElementChild,n=+t.dataset.n,base=t.innerHTML;
let setW=0;const build=()=>{t.innerHTML=base;const one=t.scrollWidth;let copies=Math.max(3,Math.ceil((v.clientWidth*2)/Math.max(one,1))+1);t.innerHTML=base.repeat(copies);setW=t.scrollWidth/copies;v.scrollLeft=setW};
build();const S={v,t,setW:()=>setW,pos:v.scrollLeft,down:false,hover:false,last:performance.now(),user:0,mouse:null,moved:0};_cz=S;
const hold=()=>{S.user=performance.now()};
v.addEventListener('pointerdown',e=>{if(e.target.closest&&e.target.closest('.czi')){S.down=true;hold()}if(e.pointerType==='mouse'){S.mouse={x:e.clientX,s:v.scrollLeft};S.moved=0}});
const up=()=>{if(!S.down&&!S.mouse)return;S.down=false;S.mouse=null;hold()};
addEventListener('pointerup',up);addEventListener('pointercancel',up);
v.addEventListener('pointermove',e=>{if(S.mouse){const d=e.clientX-S.mouse.x;if(Math.abs(d)>4)S.moved=1;v.scrollLeft=S.mouse.s-d;S.pos=v.scrollLeft}});
v.addEventListener('click',e=>{if(S.moved){e.stopPropagation();e.preventDefault();S.moved=0}},true);
v.addEventListener('pointerover',e=>{if(e.pointerType==='mouse'&&e.target.closest&&e.target.closest('.czi'))S.hover=true});v.addEventListener('pointerout',e=>{if(e.pointerType!=='mouse')return;const to=e.relatedTarget;if(!to||!to.closest||!to.closest('.czi')){S.hover=false;hold()}});v.addEventListener('mouseleave',()=>{if(S.hover){S.hover=false;hold()}});
v.addEventListener('touchstart',e=>{if(e.target.closest&&e.target.closest('.czi')){S.down=true;hold()}},{passive:true});const tend=()=>{if(S.down){S.down=false;hold()}};v.addEventListener('touchend',tend,{passive:true});v.addEventListener('touchcancel',tend,{passive:true});
v.addEventListener('wheel',hold,{passive:true});
v.addEventListener('scroll',()=>{const w=setW;if(!w)return;if(v.scrollLeft>=2*w)v.scrollLeft-=w;else if(v.scrollLeft<w*0.2)v.scrollLeft+=w;if(Math.abs(v.scrollLeft-S.pos)>2){hold();S.pos=v.scrollLeft}},{passive:true});
addEventListener('resize',()=>{if(_cz===S&&document.body.contains(v))build()});S.vis=true;if('IntersectionObserver' in window){new IntersectionObserver(en=>{const on=en[en.length-1].isIntersecting;if(on&&!S.vis){S.pos=v.scrollLeft;S.last=performance.now()}S.vis=on},{rootMargin:'60px'}).observe(v)}
if(!window._czLoop){window._czLoop=1;const loop=now=>{const S=_cz;if(S&&document.body.contains(S.v)){if(!S.vis){S.last=now;requestAnimationFrame(loop);return}const dt=Math.min(64,now-S.last)/1000;S.last=now;const idle=now-S.user>900;if(!S.down&&!S.hover&&idle&&!document.hidden&&!document.getElementById('ov').children.length){const sp=innerWidth>=900?55:42;S.pos+=sp*dt;let w=S.setW();if(S.pos>=2*w)S.pos-=w;S.v.scrollLeft=S.pos}else S.pos=S.v.scrollLeft}else if(S)S.last=now;requestAnimationFrame(loop)};requestAnimationFrame(loop)}}
/* admin: elegir productos del carrusel */
function carAdmBtn(){const n=carList().length,man=Array.isArray(db.biz.car);return `<div class="czb"><div><b>${I('tag',20)} Carrusel de ofertas y novedades</b><span class="lbl">${man?n+' de '+CZMAX+' productos elegidos':'Automático (ofertas y cartel). Elegí hasta '+CZMAX+' productos.'}</span></div><button class="pnew" onclick="carAdm()">${I('plus',18)}<span>Elegir productos</span></button></div>`}
function carAdm(){if(!Array.isArray(db.biz.car))db.biz.car=carList().map(p=>p.id);const c=db.biz.car,pr=db.products.filter(p=>p.on!==false);
ov(`<div class="sh czs"><h3 style="margin:0 0 4px">Carrusel de ofertas y novedades</h3><p class="lbl" style="margin:0 0 10px">Tocá los productos que querés mostrar en el carrusel de la tienda (máximo ${CZMAX}). Se mueve solo, de lado a lado.</p><div class="czn"><b>${c.length}</b> de ${CZMAX} elegidos</div><div class="czl">${pr.map(p=>`<button class="czr${c.includes(p.id)?' on':''}" onclick="carTg('${p.id}')"><span class="th">${ph(p)}</span><span class="czx"><b>${esc(p.name)}</b><small>${$$(p.price)}${disc(p)?' · -'+disc(p)+'%':''}${p.label?' · '+esc(p.label):''}</small></span><i>${c.includes(p.id)?I('check',18):''}</i></button>`).join('')}</div><div class="sbb"><button class="btn" style="width:100%" onclick="carDone()">Listo</button></div></div>`)}
function carTg(id){const c=db.biz.car,i=c.indexOf(id);if(i>=0)c.splice(i,1);else{if(c.length>=CZMAX)return toast('Máximo '+CZMAX+' productos en el carrusel.');c.push(id)}const sc=(document.querySelector('#ov .sh')||{}).scrollTop||0;carAdm();const n=document.querySelector('#ov .sh');if(n)n.scrollTop=sc}
function carDone(){saveSettings();closeOv();if(typeof prodTab==='function'&&$('#tb'))prodTab()}
{const _s=shop;shop=function(){_s.apply(this,arguments);try{const _q=$('#q');if(_q&&innerWidth<=420)_q.placeholder='Buscar…';carInit();const n=document.querySelector('header nav .on');if(n){const e=n.parentElement;e.scrollLeft=Math.max(0,n.offsetLeft-e.clientWidth/2+n.offsetWidth/2)}}catch(e){console.error(e)}}}

/* franja de PC del cartel «Comprá a tu manera» (solo se muestra en pantallas anchas) */
(function(){function mk(){const i=document.querySelector('.bn4i');if(!i||i.querySelector('.bn4pc'))return;const S=(d)=>`<svg viewBox="0 0 24 24" aria-hidden="true">${d}</svg>`;
const it=(ic,a,b)=>`<div class="it"><div class="ic">${S(ic)}</div><div><b>${a}</b>${b?`<small>${b}</small>`:''}</div></div>`;
i.insertAdjacentHTML('beforeend',`<div class="bn4pc"><div class="t"><b>Comprá a tu manera ✨</b><span>Productos personalizados para hacer especial cada ocasión.</span></div>`+
it('<path d="M12 3a9 9 0 1 0 0 18c1.2 0 1.8-.9 1.5-1.8-.3-.9.2-1.7 1.2-1.7H17a4 4 0 0 0 4-4C21 6.6 17 3 12 3z"/><circle cx="7.5" cy="11" r="1"/><circle cx="10" cy="7" r="1"/><circle cx="15" cy="7.5" r="1"/>','Diseño<br>a tu medida','')+
it('<rect x="3" y="6" width="18" height="12" rx="2"/><path d="M3 10h18M6 15h4"/>','Mercado Pago','o transferencia')+
it('<path d="M3 7h11v9H3zM14 10h4l3 3v3h-7"/><circle cx="7" cy="17" r="1.8"/><circle cx="17" cy="17" r="1.8"/>','Envíos a todo<br>el país','Rápidos y con<br>seguimiento')+
it('<path d="M4 14v-2a8 8 0 0 1 16 0v2"/><rect x="3" y="13" width="4" height="6" rx="1.5"/><rect x="17" y="13" width="4" height="6" rx="1.5"/><path d="M19 19c0 1.5-2 2.5-5 2.5"/>','Comprá<br>con confianza','Atención<br>personalizada')+
`<button type="button" class="cta" onclick="menuGo('cat')">Ver catálogo <span>→</span></button></div>`)}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',mk);else mk();let t=0;new MutationObserver(()=>{if(t)return;t=setTimeout(()=>{t=0;try{mk()}catch(e){}},60)}).observe(document.body||document.documentElement,{childList:true,subtree:true})})();
