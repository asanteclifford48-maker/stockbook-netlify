const V='stockbook-v1';
const SHELL=['./','index.html','config.js','manifest.webmanifest','vendor/supabase.js','vendor/xlsx.min.js','vendor/zxing.min.js','vendor/font.woff2','icons/icon-192.png','icons/icon-512.png'];
self.addEventListener('install',e=>{e.waitUntil(caches.open(V).then(c=>Promise.all(SHELL.map(u=>c.add(u).catch(()=>{})))).then(()=>self.skipWaiting()))});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(x=>x!==V).map(x=>caches.delete(x)))).then(()=>self.clients.claim()))});
self.addEventListener('fetch',e=>{
  const r=e.request,u=new URL(r.url);
  if(r.method!=='GET'||u.origin!==location.origin)return; // database calls are never cached
  e.respondWith(caches.open(V).then(async c=>{
    const hit=await c.match(r,{ignoreSearch:true});
    const net=fetch(r).then(res=>{if(res.ok)c.put(r,res.clone());return res}).catch(()=>null);
    if(hit){net.catch(()=>{});return hit}
    const res=await net;
    if(res)return res;
    if(r.mode==='navigate')return (await c.match('index.html'))||Response.error();
    return Response.error();
  }));
});
