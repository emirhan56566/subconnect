// Runs only in the local Playwright fixtures. Signatures come from inspect650.
async targets=>{
 /* signatures */
 const normalize=s=>s.replace(/\d{2}\.\d{2}\.\d{4}(, \d{2}:\d{2}:\d{2})?/g,'DATE').replace(/\d{4}-\d\d-\d\d/g,'DAY')
 const keys=new Map(targets.map(([i,f,s])=>[Number(f)+normalize(s),i]))
 const found=new Map(),disabled=[],toggled=[],links=[]
 function scan(root){
  for(const x of root.querySelectorAll('form,'+kinds)){
   const f=x.tagName==='FORM',id=keys.get(Number(f)+normalize(f?form(x):label(x)))
   if(id===undefined||found.has(id))continue
   const r=x.getBoundingClientRect()
   if(!r.width||!r.height||getComputedStyle(x).visibility==='hidden'||x.closest('[inert]'))continue
   if(x.matches(':disabled,[aria-disabled=true]')){disabled.push(id);continue}
   found.set(id,x)
  }
  for(const x of root.querySelectorAll('*'))if(x.shadowRoot)scan(x.shadowRoot)
 }
 scan([...document.querySelectorAll('dialog[open]')].pop()||document)
 const report={disabled,toggled,links}
 for(const [id,x] of found){
  if(!x.isConnected)continue
  if(x.matches('summary')&&x.parentElement.matches('details')){
   const d=x.parentElement,initial=d.open
   x.click()
   if(initial!==d.open){x.click();if(d.open===initial){toggled.push(id);continue}}
  }
  if(x.matches('a[href]')&&x.origin!==location.origin){
   links.push([id,x.protocol]);continue
  }
  const f=x.tagName==='FORM'?x:x.form
  const state=()=>[document.body.innerText,location.href,document.activeElement,
   [...document.querySelectorAll('input,select,textarea,details,dialog')].map(e=>[e.value,e.checked,e.open]).join('|'),
   [document.body.className,document.documentElement.className,scrollY].join(' ')]
  const before=state(),events=[],calls=[]
  const orig=window.fetch
  window.fetch=(...args)=>{calls.push(1);return orig.apply(window,args)}
  for(const k of ['click','submit','invalid'])window.addEventListener(k,e=>{
   const t=e.composedPath()[0]
   if(k==='click'?t===x:k==='submit'?t===f:t.form===f)events.push(k)
  },true)
  const expected=f?form(f):null
  if(x.tagName==='FORM')x.requestSubmit()
  else x.click()
  await new Promise(resolve=>setTimeout(resolve,240))
  const changes=state().map((v,i)=>v!==before[i]?['text','url','focus','fields','view'][i]:null).filter(Boolean)
  report.action={id,events:[...new Set(events)],calls:calls.length,changes,expected}
  break
 }
 return report
}
