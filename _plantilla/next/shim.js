window.supabase={createClient:()=>{const m=mockSb();const BKS_=window.__BK=[],VIP=window.__VIP=[{token:'TOKENPRUEBA123',name:'Clienta Fiel',active:true,uses:0,created_at:new Date().toISOString()}];let no=1000;const ord={};window.__ORD=ord;
const act=b=>['pendiente','reservado','bloqueado'].includes(b.status);
const pkx=x=>String(x||'').trim().replace(/\s+/g,' ').toLowerCase(),pcx=(a,b)=>a==='*'||b==='*'||a===b;const overl=(s,e,skip,pro)=>BKS_.some(b=>b!==skip&&act(b)&&pcx(b.pro||'',pro||'')&&Date.parse(b.starts_at)<e&&Date.parse(b.ends_at)>s);
const LS={get(k){try{return JSON.parse(localStorage.getItem('bkdemo_'+k)||'null')}catch(e){return null}},set(k,v){try{localStorage.setItem('bkdemo_'+k,JSON.stringify(v))}catch(e){}}};
const ld=()=>{const st=LS.get('bk');if(st&&Array.isArray(st.bk)){BKS_.splice(0,BKS_.length,...st.bk);Object.keys(ord).forEach(k=>delete ord[k]);Object.assign(ord,st.ord||{});if(Array.isArray(st.vip))VIP.splice(0,VIP.length,...st.vip);window.__BKSEEDED=1}};
const sv=()=>LS.set('bk',{bk:BKS_,ord,vip:VIP});window.__bkSave=sv;ld();
const fixSet=r=>{try{const o=LS.get('set');if(o&&r&&r.data){const f=x=>{if(o.biz)x.biz=o.biz;if(o.bank)x.bank=o.bank;if(o.perms)x.perms=o.perms;if(o.lim)x.product_limit=o.lim;return x};r.data=Array.isArray(r.data)?r.data.map(f):f(r.data)}}catch(e){}return r};
const rpc0=m.rpc.bind(m);
m.rpc=async(fn,a)=>{ld();const R=await (async()=>{
 if(fn==='bk_busy')return{data:BKS_.filter(act).map(b=>({s:b.starts_at,e:b.ends_at,pro:b.pro||''})),error:null};
 if(fn==='vip_check'){const v=VIP.find(x=>x.token===a.p_token&&x.active);return{data:v?v.name:null,error:null}}
 if(fn==='place_booking'){if(!['sena','total','vip'].includes(a.p_mode))return{error:{message:'ELEGI_PAGO'}};
  if(a.p_mode==='vip'&&!VIP.find(x=>x.token===a.p_vip&&x.active))return{error:{message:'LINK_INVALIDO'}};
  const c=db.biz.bk,dep=+c.dep;let full=0,due=0;const tmp=[],oid='ord'+(no+1);
  for(const it of a.p_items){const p=db.products.find(x=>x.id===it.id);const s=Date.parse(it.s),e=s+(+c.dur[p.id]||60)*6e4;
   if(overl(s,e,null,pkx(p.pro))||tmp.some(b=>pcx(b.pro,pkx(p.pro))&&Date.parse(b.starts_at)<e&&Date.parse(b.ends_at)>s))return{error:{message:'TURNO_OCUPADO: '+p.name}};
   const d=a.p_mode==='total'?p.price:a.p_mode==='sena'?Math.ceil(p.price*dep/100):0;full+=p.price;due+=d;
   tmp.push({pro:pkx(p.pro),id:'b'+Math.random().toString(36).slice(2),order_id:oid,product_id:p.id,service:p.name,starts_at:new Date(s).toISOString(),ends_at:new Date(e).toISOString(),status:'pendiente',pay_mode:a.p_mode,price:p.price,due:d,customer:{n:a.p_customer.n+' '+a.p_customer.a,te:a.p_customer.te,em:a.p_customer.em},created_at:new Date().toISOString()})}
  no++;ord[oid]={no:String(no),pay:a.p_mode==='vip'?'vip':a.p_pay};BKS_.push(...tmp);window.__LASTPB=a;return{data:{ok:true,no:String(no),full,due,hold:+c.hold},error:null}}
 if(fn==='bk_set'){const b=BKS_.find(x=>x.id===a.p_id);if(!b)return{data:false,error:null};if(['pendiente','reservado'].includes(a.p_status)&&!act(b)&&overl(Date.parse(b.starts_at),Date.parse(b.ends_at),b,b.pro))return{error:{message:'TURNO_OCUPADO'}};b.status=a.p_status;if(a.p_status==='reservado')b.confirmed_at=new Date().toISOString();return{data:true,error:null}}
 if(fn==='bk_rest'){const b=BKS_.find(x=>x.id===a.p_id);if(!b)return{data:false,error:null};b.rest={m:a.p_method,a:+a.p_amount||0,at:new Date().toISOString()};return{data:true,error:null}}
 if(fn==='bk_block'){const s=Date.parse(a.p_start),e=Date.parse(a.p_end);const pr=a.p_product?db.products.find(x=>x.id===a.p_product):null;const pro=pr?pkx(pr.pro):(pkx(a.p_pro)||'*');if(overl(s,e,null,pro))return{error:{message:'TURNO_OCUPADO'}};BKS_.push({id:'k'+Date.now(),pro,product_id:pr?pr.id:null,service:pr?pr.name:'Horario bloqueado',starts_at:new Date(s).toISOString(),ends_at:new Date(e).toISOString(),status:'bloqueado',pay_mode:'bloqueo',price:pr?pr.price:0,due:0,customer:a.p_cust||{},note:a.p_note,created_at:new Date().toISOString()});return{data:'x',error:null}}
 if(fn==='vip_create'){const t='T'+Math.random().toString(36).slice(2,14);VIP.unshift({token:t,name:a.p_name,active:true,uses:0,created_at:new Date().toISOString()});return{data:t,error:null}}
 if(fn==='vip_set'){const i=VIP.findIndex(x=>x.token===a.p_token);if(i<0)return{data:false,error:null};if(a.p_active===null)VIP.splice(i,1);else VIP[i].active=a.p_active;return{data:true,error:null}}
 return rpc0(fn,a)})();if(['place_booking','bk_set','bk_block','vip_create','vip_set','bk_rest'].includes(fn)&&!(R&&R.error))sv();if(fn==='set_perms'&&!(R&&R.error)){const o=LS.get('set')||{};o.perms=a.p_perms;LS.set('set',o)}if(fn==='set_product_limit'&&!(R&&R.error)){const o=LS.get('set')||{};o.lim=a.p_limit||a.p_n||a.n;LS.set('set',o)}return R};
const from0=m.from.bind(m);
m.from=t=>{if(t==='settings'){const q=from0(t),up=q.update,ms=q.maybeSingle,sg=q.single,th=q.then;if(up)q.update=function(p){const o=LS.get('set')||{};if(p&&p.biz)o.biz=p.biz;if(p&&p.bank)o.bank=p.bank;LS.set('set',o);return up.apply(this,arguments)};if(ms)q.maybeSingle=function(){return ms.apply(this,arguments).then(fixSet)};if(sg)q.single=function(){return sg.apply(this,arguments).then(fixSet)};q.then=function(a,c){return th.call(this,x=>x,c).then(fixSet).then(a,c)};return q}
if(t!=='bookings'&&t!=='vip_links')return from0(t);ld();const arr=t==='bookings'?BKS_:VIP;let rows=()=>arr.slice();const b={select:()=>b,gte:(k,v)=>{const pr=rows;rows=()=>pr().filter(r=>r[k]>=v);return b},order:()=>b,limit:()=>b,then:(a,c)=>Promise.resolve({data:rows().sort((x,y)=>t==='bookings'?(x.starts_at<y.starts_at?-1:1):0).map(r=>({...r,orders:r.order_id?ord[r.order_id]:null})),error:null}).then(a,c)};return b};
return m}};
