(()=>{
 const name=x=>x.id||x.name||x.getAttribute('aria-label')||x.innerText?.trim().slice(0,32)||x.tagName
 function audit(){
  if(!document.body)return
  const root=[...document.querySelectorAll('dialog[open]')].pop()||document.body
  const issues=new Set(),boxes=[]
  let small=0
  if(root===document.body&&document.documentElement.scrollWidth>innerWidth+2)issues.add('page overflow')
  if(root!==document.body&&root.scrollWidth>root.clientWidth+2)issues.add('dialog overflow')
  for(const x of root.querySelectorAll('button,summary,input,select,textarea,h1,h2,h3,legend')){
   const r=x.getBoundingClientRect()
   if(!r.width||!r.height||r.bottom<=0||r.top>=innerHeight||r.right<=0||r.left>=innerWidth||getComputedStyle(x).visibility==='hidden')continue
   const cx=Math.max(r.left,0)+(Math.min(innerWidth,r.right)-Math.max(r.left,0))/2
   const cy=Math.max(r.top,0)+(Math.min(innerHeight,r.bottom)-Math.max(r.top,0))/2
   if(!document.elementsFromPoint(cx,cy).includes(x))continue
   if(x.matches('button,summary,h1,h2,h3,legend')&&x.scrollWidth>x.clientWidth+3&&getComputedStyle(x).textOverflow!=='ellipsis')issues.add('clip '+name(x))
   if(innerWidth<=760&&x.matches('button,summary')&&r.height<40)small++
   for(const [b,y] of boxes){
    const l=Math.max(0,r.left,b.left),t=Math.max(0,r.top,b.top)
    const w=Math.min(innerWidth,r.right,b.right)-l,h=Math.min(innerHeight,r.bottom,b.bottom)-t
    if(w<4||h<4||x.contains(y)||y.contains(x))continue
    const hits=document.elementsFromPoint(l+w/2,t+h/2)
    if(hits.includes(x)&&hits.includes(y))issues.add('overlap '+name(y)+' / '+name(x))
   }
   boxes.push([r,x])
  }
  if(boxes.length)console.log('LAY670:'+JSON.stringify([innerWidth,root.id||'page',boxes.length,small,[...issues]]))
 }
 let pending
 function schedule(){clearTimeout(pending);pending=setTimeout(audit,35)}
 new MutationObserver(schedule).observe(document,{subtree:true,childList:true})
 addEventListener('resize',schedule);addEventListener('load',schedule)
})()
