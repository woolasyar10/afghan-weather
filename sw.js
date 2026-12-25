const CACHE='afghan-weather-v23';
const ASSETS=['./','./index.html','./manifest.webmanifest','./icon.svg'];

async function cacheSuccessfulResponse(request,response){
 if(!response||!response.ok||response.type==='opaque')return;
 try{
  const cache=await caches.open(CACHE);
  await cache.put(request,response.clone());
 }catch(error){
  // A cache failure must never turn a successful network response into a failed page load.
 }
}

self.addEventListener('install',event=>event.waitUntil(
 caches.open(CACHE).then(cache=>cache.addAll(ASSETS)).then(()=>self.skipWaiting())
));

self.addEventListener('activate',event=>event.waitUntil(
 caches.keys()
  .then(keys=>Promise.all(keys.filter(key=>key!==CACHE).map(key=>caches.delete(key))))
  .then(()=>self.clients.claim())
));

self.addEventListener('fetch',event=>{
 const request=event.request;
 if(request.method!=='GET'||new URL(request.url).origin!==location.origin)return;

 const isPage=request.mode==='navigate'||request.url.endsWith('/index.html')||request.url.endsWith('/');
 if(isPage){
  event.respondWith(
   fetch(request)
    .then(response=>cacheSuccessfulResponse(request,response).then(()=>response))
    .catch(()=>caches.match(request).then(cached=>cached||caches.match('./index.html')))
  );
  return;
 }

 event.respondWith(
  caches.match(request).then(cached=>{
   if(cached)return cached;
   return fetch(request).then(response=>
    cacheSuccessfulResponse(request,response).then(()=>response)
   );
  })
 );
});
