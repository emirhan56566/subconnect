"""Activate every owner menu shortcut and check real route state, without network rendering."""
from pathlib import Path
exec(Path('integration/fly120.test.py').read_text().split('day=p.locator')[0])
result=ev("""async()=>{
 let pending
 run=f=>pending=Promise.resolve().then(f)
 const keys=r90All().flatMap(g=>g[1].map(a=>a[0]))
 const checked=[]
 for(const key of keys){
  const btn=document.querySelector('#gw-sidebar [data-id="'+key+'"]')
  if(!btn||btn.disabled)throw Error('Missing button '+key)
  opsTab='';pending=null
  btn.click();await pending
  const expected=({erp_sos:'cases',erp_pipeline:'cases',erp_journal:'orders'})[key]||key
  if(opsTab!==expected)throw Error('Route '+key+' -> '+opsTab)
  if(key==='erp_pipeline'&&erpListView!=='kanban'||key==='erp_sos'&&opsFilter!=='sos'||key==='erp_journal'&&erpNextCaseTab!=='communication')throw Error('Filter '+key)
  checked.push(key)
 }
 return checked
}""")
assert len(result)==len(set(result)) and len(result)>50
assert not errors,errors
print('PASS',len(result),'menu routes with filter checks')
b.close();pw.stop()
