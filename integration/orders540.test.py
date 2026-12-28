"""R540 Chromium smoke test. All requests intercepted, fictional orders only."""
from pathlib import Path
src=Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0]
exec(src.replace("('erp.html',","('auftraege.html','r540-online.html','erp.html',").replace("#gw-sidebar,#board140","#orders540,[data-order540],#gw-sidebar,#board140"))
p.set_default_timeout(3700)
ev("""()=>{
 const upstream=window.fetch,id="11111111-1111-4111-8111-111111111111"
 const row={id,title:'Wohnhaus · Innenausbau',region:'Neuwied',sector:'Malerarbeiten',customer:'TEST-Muster',code:'AU-2026-001',due:'2026-12-26',tasks:2,priority:'high',stamp:'new',stage:'clarify'}
 const details={...row,process:{job_id:id,steps:Array.from({length:10},(_,i)=>({phase_no:i+1,key:'p'+i,done:i<5}))},numbers:{order_number:row.code,inquiry_number:'AN-2026-002'},description:'Test 75 m²',today:'2026-12-27',tasks:[{id:'one',title:'Muster prüfen',due:'2026-12-26'},{id:'two',title:'Ausführung planen',due:'2026-12-28'}],links:[],history:[{at:'2026-12-06T09:30:00Z',event:'number',note:row.code,total:41}],candidates:2,messages:3}
 const views=[]
 window.writes540=[]
 window.fetch=async (url,opt)=>{
 const respond=x=>new Response(JSON.stringify(x))
 if(url.endsWith('gw-v2')&&JSON.parse(opt.body).data?.op==='case')return respond({job:{...row,description:'Nur Test',budget_cents:78000},work:{priority:'high'}})
 if(url.endsWith('gw_erp_task_dependency_write')){
 const arg=JSON.parse(opt.body);writes540.push(arg)
 details.links=[{task_id:arg.p_task,prerequisite_id:arg.p_prerequisite,active:arg.p_active,revision:'1'}]
 return respond({recorded:true,external_action:false})
 }
 if(url.endsWith('gw_finance100')){
 writes540.push(JSON.parse(opt.body));details.process.finished170=false;details.process.ledger170.finished=false
 return respond({test_only:true})
 }
 if(!url.endsWith('gw_orders540'))return upstream(url,opt)
 if(window.lock540)return new Response('{}',{status:403})
 const {op,p}=JSON.parse(opt.body)
 if(op==='list')return respond({total:1,late:1,due:0,today:'2026-12-27',sectors:['Malerarbeiten'],views,rows:[row]})
 if(op==='case')return respond(details)
 if(op==='history')return respond([{at:'2026-11-30T14:00:00Z',event:'bulk',note:'Frühere Änderung',total:41}])
 writes540.push({op,p})
 if(op==='save')views.push({name:p.name,config:p})
 if(op==='bulk')row.priority=p.priority
 if(op==='arm'){details.process.finished170=true;details.process.ledger170={finished:true,staged:true,bill:{id:135,rev:8}};return respond({state:'done'})}
 return respond({saved:1})
 }
}""")
q=lambda sel:p.locator('#orders540 '+sel)
def click(k):
 q('[data-do='+k+']').first.click()
 p.wait_for_function("()=>!document.querySelector('#orders540[aria-busy]')")
def fit(name):
 for w in (320,375,430,768,1024,1440):
  p.set_viewport_size(dict(width=w,height=850))
  assert ev("""()=>['#orders540','#orders540 .body540'].every(s=>{let e=document.querySelector(s);return e.scrollWidth<=e.clientWidth+1})"""),(name,w)
  if os.getenv('GW_SCREEN') and w in (375,1440):p.screenshot(path='helper/'+name+str(w)+'.png')
 assert not errors,errors
p.on('dialog',lambda dialog:dialog.accept('Interne Prüfung') if dialog.type=='prompt' else dialog.accept())
p.locator('#board140 [data-order540]').click()
q('[data-pick]').wait_for();fit('orders')
q('[name=query]').fill('Neuwied');click('save')
q('[data-do=load]').wait_for()
click('reset');click('load')
assert q('[name=query]').input_value()=='Neuwied'
q('[data-all]').check()
q('[data-form540=bulk] select').select_option('urgent')
q('[name=reason]').fill('Testtermin')
fit('bulk')
q('[data-form540=bulk] .primary540').click()
q('output').filter(has_text='aktualisiert').wait_for()
assert ev('()=>writes540[1].p.items[0].stamp')=='new'
click('case')
q('[data-form540=link]').wait_for()
fit('case')
q('[data-form540=link] [name=reason]').fill('Erst prüfen')
q('[data-form540=link] button').click()
q('[data-do=unlink]').wait_for()
assert 'Wartet auf Muster' in q('.task540').last.inner_text()
click('unlink')
q('[data-do=unlink]').wait_for(state='detached')
click('histnext')
assert 'Frühere Änderung' in q('[data-trail]').inner_text()
click('arm')
q('[data-do=reopen]').wait_for()
click('reopen')
q('[data-do=arm]').wait_for()
assert ev("()=>writes540.at(-1).op==='reopen170'&&writes540.at(-1).v===8")
click('copy')
p.wait_for_function("()=>gwDuplicateDraft?.title.endsWith('(Kopie)')&&!busy")
assert ev("()=>gwManualKind==='order'&&gwDuplicateDraft.budget==='780'&&!gwDuplicateDraft.customer&&gwManualId!==writes540[1].p.items[0].id")
ev("()=>{route540=true;landing540()}")
q('[data-pick]').wait_for()
click('case');click('back');click('new')
assert ev("()=>gwManualKind==='order'")
ev("()=>{gwManualKind='';gwManualId='';orders540()}")
q('[data-pick]').wait_for()
ev('()=>{window.lock540=true}')
click('refresh')
p.locator('[data-form=login]').wait_for()
assert not p.locator('#orders540').count()
assert not errors,errors
b.close();pw.stop()
print('PASS R540: login guard, list, filters, saved view, bulk, 360°, links, trail, automatic close, reopen, copy, new order, logout, 6 widths')
