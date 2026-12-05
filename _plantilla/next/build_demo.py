import json,re,shutil,os
R='/home/claude/estestica/'
SRC=R+'_plantilla/next/index.html'
m=open(R+'_plantilla/fuentes/mock9.js').read()
def span(s,start):
    i=s.index('[',start);d=0
    for j in range(i,len(s)):
        if s[j]=='[':d+=1
        elif s[j]==']':
            d-=1
            if d==0:return i,j+1
P=[('s1','Extensiones de pestañas','Pestañas','Extensiones de pestañas aplicadas pelo a pelo, con un acabado natural o con más volumen según tu mirada.','img/svc-pestanas.webp',20000,''),
   ('s2','Lifting de pestañas','Pestañas','Curvamos y elevamos tus pestañas naturales para que se vean más largas y abiertas, sin extensiones.','img/svc-lifting.webp',15000,''),
   ('s3','Técnica tradicional','Pestañas','Pestañas con técnica tradicional, prolijas y naturales para el día a día.','img/svc-tradicional.webp',18000,''),
   ('s4','Estilismo de cejas','Cejas','Diseño y perfilado de cejas según las facciones de tu rostro, para enmarcar tu mirada.','img/svc-cejas.webp',9000,''),
   ('s5','Academia: formación inicial de lashistas','Academia','Formación inicial para futuras lashistas. Consultanos por fechas, modalidad y contenido del curso.','img/svc-academia.webp',120000,'NUEVO')]
PRO=dict(s1='Luciana Moyano',s2='Luciana Moyano',s3='Luciana Moyano',s4='Luciana Moyano',s5='Luciana Moyano')
rows=[dict(id=i,name=n,cat=c,descr=d,short='',price=pr,old_price=0,label=lb,colors='',variants=[],stock=999,active=True,sort=k,media=[dict(t='i',src=img)],pro=PRO[i],created_at='2026-12-0%dT10:00:00Z'%(k+1)) for k,(i,n,c,d,img,pr,lb) in enumerate(P)]
a,b=span(m,m.index('const T={products:'))
m=m[:a]+json.dumps(rows,ensure_ascii=False)+m[b:]
m=m.replace('T.products.push(r)})','})')
bk=dict(step=30,dep=30,hold=24,lead=2,ahead=30,off=[],dur=dict(s1=120,s2=60,s3=90,s4=45,s5=180),days={str(i):{'on':i!=0,'from':'08:00','to':'18:00'} for i in range(7)})
works=[dict(id='w1',t='v',src='img/demo/v1.mp4',po='img/demo/v1p.jpg',cap='Extensiones volumen natural'),dict(id='w2',t='i',src='img/demo/w1.jpg',cap='Lifting + tinte'),
       dict(id='w3',t='v',src='img/demo/v2.mp4',po='img/demo/v2p.jpg',cap='Antes y después ✨'),dict(id='w4',t='i',src='img/demo/w2.jpg',cap='Diseño de cejas'),dict(id='w5',t='i',src='img/demo/w3.jpg',cap='Técnica tradicional')]
st=dict(pol=dict(on=True,txt="📌 Política de turnos\n• Para reservar se abona una seña. La seña no se devuelve si cancelás con menos de 24 h de anticipación o si no venís.\n• Podés reprogramar una vez, avisando con 24 h de anticipación, y la seña se mantiene.\n• Tolerancia de llegada: 10 minutos.\n• Vení sin maquillaje en los ojos y sin lentes de contacto.\n¡Gracias por respetar el tiempo de todas! 💜"),
 faq=dict(on=True,items=[dict(q='¿Cuánto duran las extensiones de pestañas?',a='Entre 3 y 4 semanas. Recomendamos un retoque cada 15 a 21 días.'),dict(q='¿Cómo tengo que ir al turno?',a='Sin maquillaje en los ojos, sin lentes de contacto y con las pestañas limpias.'),dict(q='¿Qué medios de pago aceptan?',a='Transferencia y Mercado Pago para la seña o el total. El resto lo podés abonar en el studio.')]),
 rev=dict(on=True,url='https://g.page/r/ejemplo-luciana-moyano/review'),soc=dict(on=True,tk='lucianamoyano.studio'))
sx={'s1':dict(inc='Diseño de mirada personalizado, colocación pelo a pelo y cepillo de regalo.',pre='Vení sin maquillaje en los ojos y sin lentes de contacto.',post='No mojarlas por 24 h. Lavarlas con limpiador sin aceites y peinarlas todos los días.',mant='Retoque cada 15 a 21 días.',contra='Infección o irritación en los ojos, o alergia al adhesivo.')}
import datetime as _dt
_f=(_dt.date.today()+_dt.timedelta(days=21)).isoformat()
aca=dict(on=True,sub='Formación profesional para futuras lashistas',items=[dict(id='c1',imgs=['img/svc-pestanas.webp','img/demo/w1.jpg','img/demo/w2.jpg','img/svc-tradicional.webp'],t='Curso inicial de extensiones de pestañas',m='presencial',s='abierto',fecha=_f,hor='Sábados de 10 a 14 h',dur='4 encuentros',cup=6,pr=180000,dep=30,img='',desc='Aprendé desde cero la técnica de extensiones pelo a pelo con Luciana Moyano, en grupos reducidos y con práctica en modelos reales.',tem='• Anatomía de la pestaña y ciclo de crecimiento\n• Higiene, bioseguridad y materiales\n• Diseño de mirada y mapeo\n• Técnica clásica pelo a pelo\n• Retoques y retiro\n• Cómo empezar a trabajar y cobrar tus servicios',inc='Kit de inicio con materiales, apuntes y certificado de Luciana Moyano Studio.',req='Mayor de 18 años. No hace falta experiencia previa.'),dict(id='c2',imgs=['img/svc-lifting.webp','img/demo/w3.jpg'],t='Curso online de lifting de pestañas',m='online',s='proximamente',fecha='',hor='',dur='Clases grabadas + acompañamiento por WhatsApp',cup=0,pr=0,dep=0,img='',desc='Muy pronto vas a poder aprender lifting de pestañas desde tu casa, a tu ritmo, con Luciana Moyano.',tem='',inc='',req='')])
biz=dict(bk=bk,st=st,sx=sx,aca=aca,ig='lucianamoyano.studio',works=works,name='Luciana Moyano Studio',desc='Bienvenidas a LUCIANA MOYANO | Studio ✨ Extensiones de pestañas, lifting, técnica tradicional y estilismo de cejas. También somos una academia de formación inicial para futuras lashistas.',
         wa='5491140991982',tel='+54 9 11 4099-1982',dir='Martín García Merou 7010, B1757 Gregorio de Laferrere, Buenos Aires',hor='08:00 a 18:00',theme='luciana',ptheme='luciana')
perms=dict(mensajes=False,envios=False,talles=False,pedidos=False,stats=False,seguimiento=False,postcompra=False,exportar=False,stockbajo=False)
a,b=span(m,m.index('settings:['))
m=m[:a]+json.dumps([dict(id=1,perms=perms,product_limit=29,bank=dict(titular='Luciana Moyano',banco='Banco de ejemplo',alias='LUCIANA.STUDIO',cbu='0000003100012345678901',mplink='https://www.mercadopago.com.ar',instr='Enviá el comprobante por WhatsApp.'),biz=biz)],ensure_ascii=False)+m[b:]
m=m.replace('rogi.com','demo.com').replace('Rogi Creative Store (ejemplo)','Luciana Moyano (ejemplo)').replace('Rogi Creative Store.','Luciana Moyano Studio.').replace('ROGI.EJEMPLO','LUCIANA.EJEMPLO')
shim=open(R+'_plantilla/next/shim.js').read()
seed=r'''
(function(){if(window.__BKSEEDED)return;const B=window.__BK;const od=[];for(let i=1;od.length<4;i++){if(new Date(Date.now()-3*36e5+i*864e5).getUTCDay()!==0)od.push(i)}const iso=(d,hm)=>{const n=new Date(Date.now()-3*36e5+od[d-1]*864e5);return n.toISOString().slice(0,10)+'T'+hm+':00-03:00'};const PR={s1:'luciana moyano',s2:'xoana ríos',s3:'luciana moyano',s4:'xoana ríos',s5:'luciana moyano'};const add=(o)=>B.push({pro:o.product_id?PR[o.product_id]:'*',id:'seed'+B.length,created_at:new Date(Date.now()-36e5).toISOString(),...o});
add({order_id:'od1',product_id:'s1',service:'Extensiones de pestañas',starts_at:new Date(iso(1,'10:00')).toISOString(),ends_at:new Date(iso(1,'12:00')).toISOString(),status:'pendiente',pay_mode:'sena',price:20000,due:6000,customer:{n:'Ana Pérez',te:'1122334455'}});
add({order_id:'od2',product_id:'s2',service:'Lifting de pestañas',starts_at:new Date(iso(1,'14:00')).toISOString(),ends_at:new Date(iso(1,'15:00')).toISOString(),status:'reservado',pay_mode:'total',price:15000,due:15000,customer:{n:'Sofía Gómez',te:'1133445566'}});
add({order_id:'od3',product_id:'s4',service:'Estilismo de cejas',starts_at:new Date(iso(2,'09:00')).toISOString(),ends_at:new Date(iso(2,'09:45')).toISOString(),status:'reservado',pay_mode:'sena',price:9000,due:2700,customer:{n:'Carolina Díaz',te:'1144556677'}});
add({order_id:'od4',product_id:'s3',service:'Técnica tradicional',starts_at:new Date(iso(2,'11:00')).toISOString(),ends_at:new Date(iso(2,'12:30')).toISOString(),status:'pendiente',pay_mode:'vip',price:18000,due:0,customer:{n:'Clienta Fiel',te:'1155667788'}});
add({service:'Horario bloqueado',starts_at:new Date(iso(3,'13:00')).toISOString(),ends_at:new Date(iso(3,'15:00')).toISOString(),status:'bloqueado',pay_mode:'bloqueo',price:0,due:0,customer:{},note:'Curso de perfeccionamiento'});
const tk=new Date(Date.now()-3*36e5).toISOString().slice(0,10),yk=new Date(Date.now()-3*36e5-864e5).toISOString().slice(0,10);
add({order_id:'od5',product_id:'s2',service:'Lifting de pestañas',starts_at:new Date(tk+'T17:00:00-03:00').toISOString(),ends_at:new Date(tk+'T18:00:00-03:00').toISOString(),status:'reservado',pay_mode:'sena',price:15000,due:4500,customer:{n:'Martina López',te:'1166778899'}});
add({order_id:'od6',product_id:'s4',service:'Estilismo de cejas',starts_at:new Date(tk+'T09:00:00-03:00').toISOString(),ends_at:new Date(tk+'T09:45:00-03:00').toISOString(),status:'reservado',pay_mode:'total',price:9000,due:9000,customer:{n:'Julieta Ramos',te:'1177889900'}});
add({order_id:'od7',product_id:'s1',service:'Extensiones de pestañas',starts_at:new Date(yk+'T10:00:00-03:00').toISOString(),ends_at:new Date(yk+'T12:00:00-03:00').toISOString(),status:'reservado',pay_mode:'sena',price:20000,due:6000,customer:{n:'Valentina Sosa',te:'1188990011'}});
window.__ORD.od5={no:'999',pay:'transfer'};setTimeout(()=>window.__bkSave&&window.__bkSave(),0);window.__ORD.od6={no:'994',pay:'mp'};window.__ORD.od7={no:'993',pay:'transfer'};
Object.assign(window.__ORD,{od1:{no:'995',pay:'transfer'},od2:{no:'996',pay:'mp'},od3:{no:'997',pay:'transfer'},od4:{no:'998',pay:'vip'}})})();
'''
shim=shim.replace('return m}};','window.__seed&&0;return m}};')
s=open(SRC).read()
s=re.sub(r'<script src="https://cdn.jsdelivr.net/npm/@supabase/supabase-js[^"]*"></script>',lambda _:'<script>'+m+'\n'+shim+'</script>',s)
# demo aislada: otras claves de almacenamiento y sin conexión a la base real
iso_js="""<script>(function(){const SP=Storage.prototype,G=SP.getItem,S=SP.setItem,R=SP.removeItem;SP.getItem=function(k){return G.call(this,'demo:'+k)};SP.setItem=function(k,v){return S.call(this,'demo:'+k,v)};SP.removeItem=function(k){return R.call(this,'demo:'+k)}})();</script>"""
s=s.replace('<head><meta charset="utf-8">','<head><meta charset="utf-8">'+iso_js,1)
assert "const SB_URL='https://ydwbqbrdejtghydpczas.supabase.co'" in s
s=s.replace("const SB_URL='https://ydwbqbrdejtghydpczas.supabase.co'","const SB_URL='https://demo.invalid'")
s=s.replace('<link rel="preconnect" href="https://ydwbqbrdejtghydpczas.supabase.co" crossorigin>','')
s=s.replace('<title>Luciana Moyano Studio | Pestañas y cejas</title>','<title>DEMO · Luciana Moyano Studio</title><meta name="robots" content="noindex">')
# las reservas de ejemplo se cargan después de crear el cliente
s=s.replace("const sb=supabase.createClient(SB_URL,SB_KEY);","const sb=supabase.createClient(SB_URL,SB_KEY);"+seed,1)
# cinta DEMO
s=s.replace('</style></body>','.dmr{position:fixed;left:50%;transform:translateX(-50%);bottom:calc(6px + env(safe-area-inset-bottom,0px));z-index:9999;padding:3px 10px;border-radius:999px;background:#f59e0b;color:#231400;font:700 11px Inter,system-ui,sans-serif;letter-spacing:.08em;pointer-events:none;opacity:.9}body.adm .dmr{bottom:auto;top:calc(4px + env(safe-area-inset-top,0px))}\n</style><div class="dmr">DEMO · datos de prueba</div></body>')
assert 'mockSb' in s and 'demo.invalid' in s
os.makedirs(R+'img/demo',exist_ok=True)
open(R+'demo.html','w').write(s)
print('demo ok',len(s))
