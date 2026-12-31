// Only private invalidations travel on the channel. Data always comes from the guarded RPC.
function stream520(box,active,onData,onState,denied,options={}){
 let socket,joined=false,stamp='',stopped=false,pending=false,again=false,abort,wsToken
 let next=0,retry=0,sendAt=0,lastSeen=0,serial=0,failures=0,timer,observer
 const valid=()=>!stopped&&box.isConnected&&active()&&!ownerIdleExpired()
 function disconnect(){
  const s=socket;socket=null;joined=false;wsToken=null
  if(s)s.close()
 }
 function close(){
  stopped=true;clearInterval(timer);observer.disconnect();disconnect();abort?.abort()
  document.removeEventListener('visibilitychange',visibility)
 }
 function visibility(){
  if(document.hidden){disconnect();abort?.abort();onState('hidden')}
  else {retry=0;next=0;refresh()}
 }
 function connect(topic){
  if(socket||Date.now()<retry||document.hidden)return
  retry=Date.now()+30000
  try{
   const url=new URL('/realtime/v1/websocket',base)
   url.protocol='wss:';url.searchParams.set('apikey',cfg.publishableKey);url.searchParams.set('vsn','1.0.0')
   const s=new WebSocket(url),channel='realtime:'+topic
   socket=s;wsToken=token;lastSeen=Date.now()
   const join=String(++serial)
   s.onopen=()=>{
    if(!valid()||s!==socket||wsToken!==token)return s.close()
    s.send(JSON.stringify({topic:channel,event:'phx_join',payload:{config:{private:true,broadcast:{ack:false,self:false},presence:{enabled:false},postgres_changes:[]},access_token:token},ref:join}))
   }
   s.onmessage=e=>{
    if(s!==socket||!valid())return
    let m
    try{m=JSON.parse(e.data)}catch{return}
    lastSeen=Date.now()
    if(m.topic!==channel)return
    if(m.event==='phx_reply'&&m.ref===join&&m.payload?.status==='ok'){joined=true;refresh()}
    else if(m.event==='broadcast'&&m.payload?.event==='refresh'&&joined){next=Math.min(next,Date.now()+200)}
    else if(m.event==='phx_error'||m.event==='phx_close'||m.payload?.status==='error')s.close()
   }
   s.onclose=()=>{if(s===socket){socket=null;joined=false;next=0}}
   s.onerror=()=>s.close()
  }catch{disconnect()}
 }
 async function refresh(){
  if(!valid()){close();box.remove();return}
  if(document.hidden)return
  if(pending){again=true;return}
  pending=true;abort=new AbortController()
  const timeout=setTimeout(()=>abort.abort(),9000)
  next=Infinity
  try{
   const r=await fetch(base+'/rest/v1/rpc/'+(options.rpc||'gw_live520'),{method:'POST',headers:{apikey:cfg.publishableKey,Authorization:'Bearer '+token,'Content-Type':'application/json'},body:JSON.stringify({known:stamp}),cache:'no-store',signal:abort.signal})
   if(!valid()||document.hidden)return
   if([401,403].includes(r.status)){close();denied();return}
   if(!r.ok)throw Error()
   const d=await r.json()
   if(!valid()||document.hidden)return
   if(d.staging!==true||!d.version||!Number.isFinite(Date.parse(d.server))||(!Array.isArray(d.events)&&!(stamp&&d.unchanged&&stamp===d.version)))throw Error()
   if(socket&&wsToken!==token)disconnect()
   connect(d.topic)
   onData(d);stamp=d.version;failures=0
   onState(joined?'push':'poll',d.server)
   next=Math.min(next,Date.now()+(joined?(options.pushInterval||20000):5000))
  }catch{
   if(valid()&&!document.hidden){
    onState('offline');next=Date.now()+Math.min(30000,2000*2**Math.min(4,failures++))
   }
  }finally{clearTimeout(timeout);pending=false;if(again){again=false;next=0}}
 }
 function tick(){
  if(!valid()){close();box.remove();return}
  if(document.hidden)return
  const t=Date.now()
  if(socket&&t-lastSeen>(joined?48000:10000)){disconnect();next=0}
  if(joined&&socket?.readyState===1&&t-sendAt>20000){
   socket.send(JSON.stringify({topic:'phoenix',event:'heartbeat',payload:{},ref:String(++serial)}));sendAt=t
  }
  if(t>=next&&!pending)refresh()
 }
 observer=new MutationObserver(()=>{if(!box.isConnected)close()})
 observer.observe(document.body,{childList:true})
 document.addEventListener('visibilitychange',visibility)
 timer=setInterval(tick,400);refresh()
 return {refresh,close}
}
