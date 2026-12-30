"""Instrument one isolated Playwright regression suite. No customer data or remote log uploads."""
import os,sys,runpy,json,collections
from pathlib import Path
from playwright.sync_api import Browser
assert __debug__
suite=Path(sys.argv[1])
assert suite.parent==Path('integration') and suite.name.endswith('.test.py')
dest=Path(sys.argv[2])
dest.mkdir(exist_ok=True,parents=True)
events=collections.defaultdict(set)
init=r"""(()=>{
 const kinds='button,[role=button],input[type=submit],summary,a[href]', seen=new Set
 function label(x){
  const k=[...x.attributes].filter(a=>a.name.startsWith('data-')&&!/^data-(id|job|v|index|key|ref)$/.test(a.name))
  const key=k.map(a=>a.name+(/(do|op|action|form|start|page|tab|view|go|open|app|nav)/i.test(a.name)?'='+a.value:'')).join('/')
  return (key||x.getAttribute('aria-label')||x.title||x.id||x.textContent.trim()||x.tagName).replace(/[\da-f-]{20,}/gi,'*').replace(/\d{1,3}([.,]\d+)?\s?€/g,'€').replace(/\s+/g,' ').slice(0,100)
 }
 function form(x){return x.dataset.form||x.dataset.operation||x.getAttribute('id')||[...Array.from(x.elements||[])].map(i=>i.name||i.id).filter(Boolean).join(',').slice(0,120)||'unnamed'}
 function emit(k,v){const msg=JSON.stringify([k,v]);if(!seen.has(msg)){seen.add(msg);console.debug('QA650'+msg)}}
 for(const t of ['click','submit','invalid','change'])addEventListener(t,e=>{
  const x=e.composedPath()[0]
  if(t==='click'){const b=x.closest(kinds);if(b)emit('clicked',label(b))}
  else if(x.tagName==='FORM'||x.form?.tagName==='FORM')emit(t,form(x.form||x))
 },true)
 // Record potential delegation paths without executing business actions.
 const bindings={click:new WeakSet,submit:new WeakSet},add=EventTarget.prototype.addEventListener
 EventTarget.prototype.addEventListener=function(type,...args){
  if(type==='click'||type==='submit')bindings[type].add(this)
  return add.call(this,type,...args)
 }
 const wired=(x,k)=>{
  for(let n=x;n;n=n.parentNode||n.host)if(n['on'+k]||bindings[k].has(n))return true
  return bindings[k].has(window)
 }
 function scan(root){
  const boxes=[]
  for(const x of root.querySelectorAll('form,'+kinds+',input,select,textarea')){
   const r=x.getBoundingClientRect()
   if(!r.width||!r.height||getComputedStyle(x).visibility==='hidden')continue
   if(x.tagName==='FORM'){
    const name=form(x)
    emit('forms',name)
    if(!wired(x,'submit'))emit('formPathMissing',name)
    try{
     const fields=Array.from(x.elements||[]), values=new FormData(x)
     for(const f of fields)if(f.willValidate&&f.validity&&!f.validity.valid)emit('constraints',name)
     if(!fields.length)emit('emptyForm',name)
     else emit('serialized',name)
    }catch{emit('serializeError',name)}
    continue
   }
   const button=x.matches(kinds),l=button?label(x):x.name||x.id||x.type
   if(button){emit('buttons',l);
    if(!x.disabled&&!x.matches('summary,a[href]')&&!wired(x,'click')&&!(x.form&&x.type==='submit'))emit('pathMissing',l);
    if(!x.disabled&&x.matches('button')&&!x.textContent.trim()&&!x.title&&!x.getAttribute('aria-label')&&!x.querySelector('img[alt],svg title'))emit('emptyLabel',l);
    if(x.disabled)emit('disabled',l)}
   else emit('fields',l)
   if(r.bottom<0||r.top>innerHeight||r.left>innerWidth||r.right<0)continue
   if(x.matches('button,summary')&&x.scrollWidth>x.clientWidth+3&&getComputedStyle(x).textOverflow!=='ellipsis')emit('clip',innerWidth+' '+l)
   if(!x.matches('button,input,textarea,select'))continue
   for(const [b,z,y] of boxes){
    const w=Math.min(r.right,b.right)-Math.max(r.left,b.left), h=Math.min(r.bottom,b.bottom)-Math.max(r.top,b.top)
    if(w>3&&h>3&&!y.contains(x)&&!x.contains(y)&&x.closest('form,header,footer,nav,dialog,section,main,aside,details')===y.closest('form,header,footer,nav,dialog,section,main,aside,details')&&
      document.elementsFromPoint(Math.max(r.left,b.left)+w/2,Math.max(r.top,b.top)+h/2).filter(t=>t===x||t===y).length===2)
     emit('overlap',innerWidth+' '+z+' | '+l)
   }
   boxes.push([r,l,x])
  }
  for(const x of root.querySelectorAll('*'))if(x.shadowRoot)scan(x.shadowRoot)
 }
 let timer
 function audit(){clearTimeout(timer);timer=setTimeout(()=>{if(document.body){scan([...document.querySelectorAll('dialog[open]')].pop()||document);if(document.documentElement.scrollWidth>innerWidth+2)emit('overflow',innerWidth+' '+location.pathname)}},45)}
 new MutationObserver(audit).observe(document,{subtree:true,childList:true})
 addEventListener('resize',audit);addEventListener('load',audit);addEventListener('click',audit,true)
})()"""
orig=Browser.new_page
def page(*args,**kwargs):
 p=orig(*args,**kwargs)
 def log(m):
  if m.text.startswith('QA650'):
   k,v=json.loads(m.text[5:])
   events[k].add(v)
 p.on('console',log)
 p.add_init_script(init)
 return p
Browser.new_page=page
sys.argv=[str(suite)]
try:runpy.run_path(str(suite),run_name='__main__')
finally:(dest/(suite.stem+'.json')).write_text(json.dumps({k:sorted(v) for k,v in events.items()},ensure_ascii=False))
