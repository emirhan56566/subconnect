// R656 · read-only external provider telemetry; no webhook credentials, logs or secret values are returned.
// Authorization is the same owner+MFA+lease gate as the ERP read RPC.
type Obj = Record<string, any>
const origins=new Set(["https://gewerkora-staging.onrender.com","https://gewerkora-erp-staging.onrender.com","http://127.0.0.1:8870","http://localhost:8870"])
const branch="gewerkora-marketplace-v2",repo="emirhan56566/subconnect"
const stamp=(x:unknown)=>typeof x==="string"&&Number.isFinite(Date.parse(x))?x:null
const short=(x:unknown,n=100)=>typeof x==="string"?x.replace(/[\x00-\x1f\x7f]/g," ").slice(0,n):""
const state=(x:unknown)=>['queued','pending','requested','waiting','created','build_pending','INITIALIZING','QUEUED'].includes(String(x))?'waiting':
 ['in_progress','running','building','deploying','build_in_progress','deploy_in_progress','BUILDING'].includes(String(x))?'running':
 ['success','succeeded','completed','live','READY','ready'].includes(String(x))?'done':
 ['failure','failed','error','ERROR','cancelled','canceled','CANCELED','timed_out','build_failed','update_failed','pre_deploy_failed'].includes(String(x))?'error':'recorded'
function event(id:string,source:string,trace:string,ts:unknown,label:string,status:string,detail:Obj,code?:string){const t=stamp(ts);return t?{id:'ext/'+id,source,area:'development',trace,ts:t,label,state:status,mode:'external',person:source,detail,code}:null}
async function request(url:string,headers:Record<string,string>={}){
 const res=await fetch(url,{headers:{Accept:'application/json',...headers},redirect:'error',signal:AbortSignal.timeout(7000)})
 if(!res.ok)throw new Error('HTTP '+res.status)
 const data=await res.json();return data
}
const safeFailure=(e:unknown)=>{let msg=e instanceof Error?e.message:"";return /^HTTP \d{3}$/.test(msg)?msg:"Verbindung nicht bestätigt"}
async function github(){
 const h:Record<string,string>={'User-Agent':'Gewerkora-Staging-OCC','X-GitHub-Api-Version':'2022-11-28','Accept':'application/vnd.github+json'}
 const key=Deno.env.get('GW_OCC_GITHUB_TOKEN');if(key)h.Authorization='Bearer '+key
 const prefix='https://api.github.com/repos/'+repo
 const [commits,runs]=await Promise.all([request(prefix+'/commits?sha='+branch+'&per_page=15',h),request(prefix+'/actions/runs?branch='+branch+'&per_page=15',h)])
 if(!Array.isArray(commits)||!Array.isArray(runs?.workflow_runs))throw Error('Ungültige Antwort')
 const out:any[]=[]
 for(const c of commits){const sha=short(c.sha,40);if(!/^[a-f0-9]{40}$/.test(sha))continue
  out.push(event('gh/commit/'+sha,'GitHub','dev/'+sha,c.commit?.committer?.date,'Commit erfasst', 'done',{commit:sha.slice(0,12),branch},sha.slice(0,8)))}
 for(const r of runs.workflow_runs){if(!Number.isSafeInteger(r.id))continue;const sha=short(r.head_sha,40);const tr=/^[a-f0-9]{40}$/.test(sha)?'dev/'+sha:'gh/run/'+r.id
  out.push(event('gh/run/'+r.id+'/created','GitHub',tr,r.created_at,'CI-Lauf angelegt','recorded',{workflow:short(r.name),run:r.id,status:short(r.status),commit:sha.slice(0,12)},sha.slice(0,8)))
  if(stamp(r.run_started_at))out.push(event('gh/run/'+r.id+'/started','GitHub',tr,r.run_started_at,'CI-Lauf gestartet',r.status==='in_progress'?'running':'recorded',{workflow:short(r.name),run:r.id,commit:sha.slice(0,12)},sha.slice(0,8)))
  if(r.status==='completed'&&stamp(r.updated_at))out.push(event('gh/run/'+r.id+'/completed','GitHub',tr,r.updated_at,'CI-Lauf beendet',state(r.conclusion),{workflow:short(r.name),run:r.id,conclusion:short(r.conclusion),commit:sha.slice(0,12)},sha.slice(0,8)))
 }
 return {source:'GitHub',state:'connected',detail:'Öffentliche Commits und CI-Läufe · bis zu 15 je Typ',events:out.filter(Boolean)}
}
async function render(){
 const token=Deno.env.get('GW_OCC_RENDER_TOKEN')
 if(!token)return {source:'Render',state:'unconfigured',detail:'Deployment-API nicht konfiguriert; getrennte öffentliche Dienstprüfung verfügbar',events:[]}
 const services=['srv-dclf4nuc6qcc73d1njf0','srv-dceobmrncjis73aoft6g']
 const results=await Promise.all(services.map(service=>request('https://api.render.com/v1/services/'+service+'/deploys?limit=10',{Authorization:'Bearer '+token})))
 const out:any[]=[]
 for(let i=0;i<results.length;i++){if(!Array.isArray(results[i]))throw Error('Ungültige Antwort')
 for(const raw of results[i]){const d=raw.deploy??raw,id=short(d.id,100),sha=short(d.commit?.id,40);if(!id)continue
  const tr=/^[a-f0-9]{40}$/.test(sha)?'dev/'+sha:'render/'+id,code=sha.slice(0,8)
  const detail={service:i===0?'ERP-Staging':'Web-Staging',commit:sha.slice(0,12),deploy:id,status:short(d.status)}
  out.push(event('render/'+id+'/created','Render',tr,d.createdAt,'Bereitstellung angelegt','recorded',detail,code))
  if(stamp(d.startedAt))out.push(event('render/'+id+'/start','Render',tr,d.startedAt,'Bereitstellung gestartet',d.finishedAt?'recorded':state(d.status),detail,code))
  if(stamp(d.finishedAt))out.push(event('render/'+id+'/end','Render',tr,d.finishedAt,'Bereitstellung beendet',state(d.status),detail,code))
 }}
 return {source:'Render',state:'connected',detail:'Staging-Deployments · bis zu 10 je Dienst',events:out.filter(Boolean)}
}
async function vercel(){
 const key=Deno.env.get('GW_OCC_VERCEL_TOKEN'),project=Deno.env.get('GW_OCC_VERCEL_PROJECT_ID')
 if(!key||!project)return {source:'Vercel',state:'unconfigured',detail:'Deployment-Zugang nicht konfiguriert',events:[]}
 if(!/^[A-Za-z0-9_-]{1,128}$/.test(project))throw Error('Konfiguration')
 const q=new URLSearchParams({projectId:project,limit:'10'})
 const team=Deno.env.get('GW_OCC_VERCEL_TEAM_ID');if(team&&/^[A-Za-z0-9_-]{1,128}$/.test(team))q.set('teamId',team)
 const r=await request('https://api.vercel.com/v6/deployments?'+q,{Authorization:'Bearer '+key})
 if(!Array.isArray(r.deployments))throw Error('Ungültige Antwort')
 const out:any[]=[]
 for(const d of r.deployments){const id=short(d.uid,100),sha=short(d.meta?.githubCommitSha,40);if(!id||!Number.isFinite(d.created))continue
  const detail={deploy:id,state:short(d.state??d.readyState),commit:sha.slice(0,12),target:short(d.target)}
  const tr=/^[a-f0-9]{40}$/.test(sha)?'dev/'+sha:'vercel/'+id
  out.push(event('vercel/'+id+'/created','Vercel',tr,new Date(d.created).toISOString(),'Bereitstellung angelegt',state(d.state??d.readyState),detail,sha.slice(0,8)))
  if(Number.isFinite(d.ready))out.push(event('vercel/'+id+'/end','Vercel',tr,new Date(d.ready).toISOString(),'Bereitstellung bereit',state(d.state??d.readyState),detail,sha.slice(0,8)))
 }
 return {source:'Vercel',state:'connected',detail:'Projekt-Deployments · bis zu 10',events:out.filter(Boolean)}
}
async function health(){
 const started=Date.now()
 const r=await fetch('https://gewerkora-erp-staging.onrender.com/health',{redirect:'error',signal:AbortSignal.timeout(8000)})
 if(!r.ok)throw Error('HTTP '+r.status)
 const b=await r.json()
 const version=short(b.version??b.release,32)
 return {source:'Render ERP /health',state:'connected',detail:'HTTP '+r.status+' · '+(Date.now()-started)+' ms'+(version?' · '+version:''),events:[]}
}
let cache:Obj|null=null,cacheAt=0,pending:Promise<Obj>|null=null
async function snapshot(){
 if(cache&&Date.now()-cacheAt<180000)return cache
 if(pending)return pending
 pending=(async()=>{
  const results=await Promise.all([['GitHub',github],['Render',render],['Vercel',vercel],['Render ERP /health',health]].map(async ([name,fn])=>{
   try{return await (fn as ()=>Promise<Obj>)()}catch(e){return {source:name,state:'unavailable',detail:safeFailure(e),events:[]}}
  }))
  const events=results.flatMap(r=>r.events??[])
  const value={server:new Date().toISOString(),sources:results.map(({events,...r})=>r),events}
  cache=value;cacheAt=Date.now();return value
 })()
 try{return await pending}finally{pending=null}
}
Deno.serve(async(req:Request)=>{
 const origin=req.headers.get('origin')??''
 const cors={'Access-Control-Allow-Origin':origins.has(origin)?origin:'https://gewerkora-staging.onrender.com','Access-Control-Allow-Headers':'authorization, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS','Vary':'Origin','Cache-Control':'no-store','Content-Type':'application/json'}
 const reply=(status:number,body:Obj)=>new Response(JSON.stringify(body),{status,headers:cors})
 if(!origins.has(origin))return reply(403,{error:'Origin nicht erlaubt'})
 if(req.method==='OPTIONS')return new Response(null,{status:204,headers:cors})
 if(req.method!=='POST')return reply(405,{error:'Methode nicht erlaubt'})
 const authorization=req.headers.get('authorization')??'',apikey=req.headers.get('apikey')??''
 if(!/^Bearer [A-Za-z0-9_.-]{16,8192}$/.test(authorization)||!apikey)return reply(401,{error:'Anmeldung erforderlich'})
 try{
  const supabase=Deno.env.get('SUPABASE_URL');if(!supabase)return reply(503,{error:'Testprojekt nicht konfiguriert'})
  const check=await fetch(supabase+'/rest/v1/rpc/gw_occ656_access',{method:'POST',headers:{authorization,apikey,'Content-Type':'application/json'},body:'{}',redirect:'error',signal:AbortSignal.timeout(6000)})
  if(!check.ok||await check.json()!==true)return reply(403,{error:'Inhaberfreigabe erforderlich'})
  return reply(200,await snapshot())
 }catch{return reply(503,{error:'Externe Überwachung nicht bestätigt'})}
})
