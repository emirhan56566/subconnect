// npm install --no-save jsdom@26
const {JSDOM}=require('jsdom'),fs=require('fs'),assert=require('node:assert/strict')
const dom=new JSDOM(fs.readFileSync('staging-public/index.html','utf8'),{url:'https://test.invalid/',runScripts:'outside-only',pretendToBeVisual:true})
const w=dom.window,d=w.document
w.GW_V2_CONFIG={cloud:true,url:'https://oyyvkppkqtermfzqbbeb.supabase.co',enabled:true,publishableKey:'sb_publishable_fake'}
w.HTMLDialogElement.prototype.showModal=function(){this.open=true}
w.HTMLDialogElement.prototype.close=function(){this.open=false;this.dispatchEvent(new w.Event('close'))}
w.HTMLElement.prototype.scrollIntoView=()=>{}
w.scrollTo=()=>{}
w.TextEncoder=TextEncoder;w.TextDecoder=TextDecoder
const job='11111111-1111-4111-8111-111111111111'
let state='empty'
w.URL.createObjectURL=()=> 'blob:https://test.invalid/test'
w.URL.revokeObjectURL=()=>{}
const wait=()=>new Promise(r=>setTimeout(r,25))
let calls=0
w.fetch=async (url,options)=>{
 if(url.endsWith('gw_invoice_trial83')){
  const args=JSON.parse(options.body)
  assert.equal(args.p_job,job)
  if(args.p_action==='create')assert.equal(args.p_gross,71400)
  state=({read:state,create:'draft',approve:'approved',send:'sent',pay:'paid',reset:'empty'})[args.p_action]
  return {ok:true,json:async()=>({state,today:'2026-12-22',due:'2027-01-05',gross:71400,id:state==='empty'?null:1,pdf:btoa('%PDF-1.4'),test_only:true,external_action:false,number:'GW-PROBE-2026-000001'})}
 }
 if(url.endsWith('gw_owner_actions_unlock'))return {ok:true,json:async()=>({unlocked:true})}
 assert(url.endsWith('/gw_erp_quality_save'))
 calls++
 return {ok:false,status:403,json:async()=>({message:'Fresh TOTP verification required',code:'42501'})}
}
async function test(){
 const script=fs.readFileSync('staging-public/marketplace-staging.js','utf8')
 w.eval(script.replace("render().catch(()=>msg('error',true));",'')+`
 token='test';ownerSessionReady=true;view='operations';profile={owner:true};opsCase='${job}';
 ownerLastActivity=ownerSessionStarted=Date.now();ownerSessionCheck=async()=>{};
 gwProcessCurrent={job_id:opsCase,pilot:true,next:{phase_no:9},steps:[]};
 document.querySelector('#app').innerHTML=gwQPanel(gwProcessCurrent,{key:'invoice'});
 ownerVerifiedFactors=async()=>[{id:opsCase}];
 ownerSecurityStatus=async()=>({aal2:true,fresh_totp:true});
 ownerAuthRequest=async path=>path.endsWith('/challenge')?{id:opsCase}:{access_token:'renewed'};
 window.trialMarkup=gwTrialBox83(opsCase);window.inspectJob=()=>[token,opsCase];window.show=gwShowIssue;window.fail=gwFailure;
 `)
 const f=d.querySelector('form[data-form="gw_quality"]')
 for(const field of f.querySelectorAll('textarea'))field.value='Testfall behalten'
 f.querySelector('select').selectedIndex=1
 f.requestSubmit();await wait()
 assert.equal(calls,1)
 const toast=d.querySelector('#gw-action-toast')
 assert.match(toast.textContent,/fünf Minuten/)
 const b=toast.querySelector('[aria-controls="gw-error-help"]')
 b.click();assert.equal(d.querySelector('#gw-error-help').hidden,false)
 b.click();assert.equal(d.querySelector('#gw-error-help').hidden,true)
 ;[...toast.querySelectorAll('button')].find(x=>x.textContent==='Code bestätigen').click();await wait()
 d.querySelector('dialog input').value='123456';d.querySelector('dialog form').requestSubmit();await wait()
 assert.deepEqual([...w.inspectJob()],['renewed',job])
 assert.equal(calls,1);assert.equal(f.querySelector('textarea').value,'Testfall behalten')
 w.show(w.fail({message:'Invalid test due date'},400));assert.match(toast.textContent,/Zahlungsziel/)
 w.show(w.fail({message:'raw private text'},500));assert(!toast.textContent.includes('raw private text'))
 toast.querySelector('[data-gw-toast-close]').click();assert(toast.hidden)
 d.querySelector('#app').innerHTML=w.trialMarkup
 async function click(op,expected){
  d.querySelector('[data-trial-action="'+op+'"]').click();await wait()
  assert.equal(state,expected)
 }
 await click('read','empty');await click('create','draft')
 assert(d.querySelector('[data-trial-pdf] iframe'))
 await click('approve','draft')
 assert.match(toast.textContent,/Prüfung des Testbelegs fehlt/)
 d.querySelector('[data-seen]').click()
 await click('approve','approved');await click('send','sent');await click('pay','paid')
 assert.match(d.querySelector('[data-trial-result]').textContent,/Testzahlung verbucht.*714,00/)
 console.log('OK · Testrechnung, Vorschau, Freigabe, Versand und Zahlung')
 console.log('OK · Simulierte Übergabe, 403, Hilfe, Authenticator, Akte und Eingaben erhalten, keine Doppelbuchung, Zahlungsziel, Fehlerfilter')
}
test().catch(e=>{console.error(e);process.exitCode=1}).finally(()=>w.close())
