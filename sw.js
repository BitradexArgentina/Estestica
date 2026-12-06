/* Luciana Moyano Studio - avisos push del panel */
self.addEventListener('install',()=>self.skipWaiting());
self.addEventListener('activate',e=>e.waitUntil(self.clients.claim()));
self.addEventListener('push',e=>{
  let d={};
  try{d=e.data?e.data.json():{}}catch(_){d={title:'🔔 Nuevo pedido',body:e.data?e.data.text():''}}
  e.waitUntil(self.registration.showNotification(d.title||'🔔 Nuevo pedido',{
    body:d.body||'Entró un pedido nuevo',
    icon:'lm2-icon-192.png',badge:'lm2-badge.png',
    tag:d.tag||'lm-pedido',renotify:true,requireInteraction:true,silent:false,
    vibrate:d.vibrate||[300,120,300,120,300],
    data:{url:d.url||'/#admin'}
  }));
});
self.addEventListener('notificationclick',e=>{
  e.notification.close();
  const url=(e.notification.data&&e.notification.data.url)||'/#admin';
  e.waitUntil(self.clients.matchAll({type:'window',includeUncontrolled:true}).then(l=>{
    for(const c of l){if('focus' in c){try{c.navigate(url)}catch(_){}return c.focus()}}
    return self.clients.openWindow(url);
  }));
});
