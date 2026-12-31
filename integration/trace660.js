// Playwright, synthetic offline fixtures only. Keep the traces outside Git.
async targets=>{
 /* signatures */
 const wanted=new Map(targets.map(([i,f,s])=>[Number(f)+s,i]))
 const visible=x=>x.getClientRects().length&&getComputedStyle(x).visibility!=='hidden'&&!x.closest('[inert],[aria-busy=true]')
 const roots=[...document.querySelectorAll('dialog[open]')].slice(-1)
 if(!roots.length)roots.push(document)
 let x,id
 for(const root of roots){
  for(const node of root.querySelectorAll('*'))if(node.shadowRoot)roots.push(node.shadowRoot)
  for(const n of root.querySelectorAll('form,'+kinds)){
   const f=n.tagName==='FORM',i=wanted.get(Number(f)+(f?form(n):label(n)))
   if(i===undefined||!visible(n)||n.matches(':disabled,[aria-disabled=true]'))continue
   x=n;id=i;break
  }
  if(x)break
 }
 if(!x)return {}
 const f=x.tagName==='FORM'?x:x.form
 const attrs=t=>t?[t.id,t.name,t.className,t.tagName,t.type,t.getAttribute('aria-label'),JSON.stringify(t.dataset)].join('|'):''
 const state=()=>{
  const dialog=[...document.querySelectorAll('dialog[open]')].pop()
  const scope=dialog||document
  const get=sel=>[...scope.querySelectorAll(sel)].filter(visible)
  const ids=get('[id]').map(n=>n.id)
  const fields=get('input,textarea,select').map(n=>[n.name||n.dataset.field||n.id,n.value.slice(0,100),n.checked,n.validity.valid])
  const text=(dialog||document.body).innerText
  return {dialog:dialog?.id,ids,fields,text,focus:attrs(document.activeElement),scroll:scrollY,
   headings:get('h1,h2,h3,h4,legend,output,[role=status],[role=alert]').map(n=>n.innerText.slice(0,200)),
   pressed:get('[aria-pressed=true],[aria-selected=true],details[open]').map(attrs),
   cls:document.documentElement.className+' '+document.body.className,
   rows:get('tr,fieldset').length}
 }
 const events=[],calls=[],prompts=[],scrolls=[]
 const before=state(),item=attrs(x),title=x.innerText.slice(0,110)
 const orig=window.fetch
 window.fetch=async(...args)=>{
  let data
  try{data=JSON.parse(args[1]?.body)}catch{}
  const r={url:String(args[0]).split('/').pop().split('?')[0],data:JSON.stringify(data)?.slice(0,1200)}
  calls.push(r)
  try{const response=await orig.apply(window,args);r.status=response.status;return response}
  catch(e){r.error=e.message;throw e}
 }
 for(const k of ['confirm','prompt','alert']){
  const fn=window[k]
  window[k]=(...a)=>{prompts.push(String(a[0]));return fn.apply(window,a)}
 }
 const scroll=Element.prototype.scrollIntoView
 Element.prototype.scrollIntoView=function(...a){scrolls.push(attrs(this));return scroll.apply(this,a)}
 for(const k of ['click','submit','invalid'])window.addEventListener(k,e=>{
  const t=e.composedPath()[0]
  if(k==='click'?t===x:k==='submit'?t===f:t.form===f)events.push([k,t.name,t.validationMessage])
 },true)
 if(x.tagName==='FORM'){
  /* fill */
  x.requestSubmit()
 }else x.click()
 const sleep=ms=>new Promise(r=>setTimeout(r,ms))
 await sleep(350)
 for(let i=0;i<30&&(document.querySelector('[aria-busy=true]')||calls.some(c=>!c.status&&!c.error));i++)await sleep(75)
 return {action:{id,events,calls,prompts,scrolls,item,title,before,after:state()}}
}
