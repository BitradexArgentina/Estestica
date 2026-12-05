/* ===== Avisos chicos y rápidos + Guardar / Cancelar en todo el panel ===== */
function toast(t){let e=$('#ts');if(!e){e=document.createElement('div');e.id='ts';e.setAttribute('role','status');document.body.appendChild(e)}e.textContent=t;e.classList.add('show');clearTimeout(e._t);e._t=setTimeout(()=>e.classList.remove('show'),Math.min(3200,1200+String(t).length*28))}
let _o4base=null,_o4d=false;const _o4sv=saveSettings;
function o4Snap(){try{_o4base=JSON.stringify({bank:db.bank,biz:db.biz})}catch(e){}}
function o4Bar(){let e=$('#o4');if(!_o4d){if(e)e.remove();return}if(!e){e=document.createElement('div');e.id='o4';e.setAttribute('role','region');e.innerHTML='<span><i></i>Sin guardar</span><div><button class="o4c" onclick="o4Cancel()">Cancelar</button><button class="o4s" onclick="o4Save()">Guardar</button></div>';document.body.appendChild(e)}}
saveSettings=function(){if(!window._sess)return _o4sv.apply(this,arguments);_o4d=true;o4Bar()};
function o4Save(){_o4d=false;o4Bar();_o4sv();o4Snap()}
function o4Cancel(){if(_o4base){try{const o=JSON.parse(_o4base);db.bank=o.bank;db.biz=o.biz}catch(e){}}_o4d=false;o4Bar();try{applyTheme(db.biz.theme);applyPanelTheme()}catch(e){}toast('Cambios descartados');try{admTab(tab,typeof _nv!=='undefined'?_nv:undefined)}catch(e){}}
{const _la=loadAll;loadAll=async function(){const k=_o4d?{b:db.biz,a:db.bank}:null;const r=await _la.apply(this,arguments);if(k){db.biz=k.b;db.bank=k.a}else o4Snap();return r}}
{const _ao=admOut;admOut=function(){_o4d=false;o4Bar();return _ao.apply(this,arguments)}}
addEventListener('beforeunload',e=>{if(_o4d){e.preventDefault();e.returnValue=''}});
