"""Form-to-RPC contracts with isolated fake acknowledgement and fresh browser state."""
from pathlib import Path
assert __debug__
exec(Path('integration/fixture655.py').read_text())
fixture('guide560','assert ev("""()=>testGuide.steps.length')
try:
 ev("""()=>{
 const fn=window.fetch
 window.saved660=[]
 window.fetch=async (url,opt)=>{
  const op=url.split('/').pop()
  if(!['gw_erp_process_write','gw_erp_process_work_write','gw_erp_quality_save','gw_erp_order_doc_batch'].includes(op))return fn(url,opt)
  const data=JSON.parse(opt.body)
  saved660.push({op,data})
  const result={recorded:true,external_action:false,step:{key:data.p_step,done:false}}
  if(op==='gw_erp_order_doc_batch')return new Response('{}',{status:409})
  return new Response(JSON.stringify(result))
 }
 }""")
 for index,kind in enumerate(['note','waiting','final','document','request','contacted','offers']):
  ev("""async kind=>{
   await setup560()
   const d=testGuide
   for(const x of d.steps)x.hash='a'.repeat(64)
   const editor=['request','contacted','offers'].includes(kind)
   d.workbench.candidates=[{id:'33333333-3333-4333-8333-333333333333',name:'Testbetrieb'}]
   const step=d.steps.find(x=>x.key===(editor?kind:kind==='final'?'report':'contact'))
   document.querySelector('#app').innerHTML=editor?gwWorkEvidencePanel(d,step):kind==='document'?gwProofPanel(d.job_id,[],true):gwProcessStepForm(d,step)
   if(editor)document.querySelector('#app').style.paddingLeft='320px'
   document.querySelectorAll('details').forEach(n=>n.open=true)
   document.querySelector('#gw-proof-direct')?.removeAttribute('hidden')
  }""",kind)
  f=p.locator('[data-form='+{'note':'gw_work_write','waiting':'gw_process_write','final':'gw_quality','document':'order_doc_write','request':'gw_work_write','contacted':'gw_work_write','offers':'gw_work_write'}[kind]+']')
  if kind=='note':f=f.filter(has=p.locator('[name=work_action][value=note]'))
  assert f.count()==1,(kind,f.count())
  if kind in ('note','waiting'):f.locator('[name=note]').fill('Kundenwunsch 660')
  if kind in ('request','contacted','offers'):
   for name,value in dict(title='Renovierung',region='Bonn',description='Trockenbau',result='Rückruf Testbetrieb',reference='AN-660',date='2026-01-03',amount='230.20',source_note='Angebot per Post').items():
    field=f.locator('[name=w_'+name+']')
    if field.count():field.fill(value)
   for name in ['candidate','channel','basis']:
    field=f.locator('[name=w_'+name+']')
    if field.count():field.select_option(index=1)
   f.locator('[name=w_confirmed]').check()
   assert f.evaluate('x=>x.reportValidity()')
  if kind=='waiting':
   f.locator('[name=operation]').select_option('wait_customer')
   f.locator('[name=due]').fill('2027-01-20')
   f.locator('[name=confirm_process]').evaluate('x=>x.click()')
  if kind=='final':
   for field in f.locator('textarea').all():field.fill('Testbericht 660')
   for field in f.locator('select').all():field.select_option(index=1)
  if kind=='document':
   f.evaluate('x=>x.requestSubmit()')
   assert ev('()=>saved660.length')==index
   f.locator('[name=proof_kind]').select_option('service_evidence')
   f.locator('[name=confirm_doc]').evaluate('x=>x.click()')
  f.evaluate('x=>x.requestSubmit()')
  p.wait_for_function('()=>!busy')
  assert ev('()=>saved660.length')==index+1,(kind,ev("()=>document.body.innerText.slice(-300)"))
  record=ev('()=>saved660.at(-1)')
  data=record['data']
  assert data['p_job']=='11111111-1111-4111-8111-111111111111'
  if kind in ('request','contacted','offers'):
   assert data['p_step']==kind
   if kind=='request':assert data['p_action']=='request_edit' and data['p_data']['region']=='Bonn'
   else:
    assert data['p_data']['candidate']=='33333333-3333-4333-8333-333333333333'
    if kind=='contacted':assert data['p_action']=='contact' and data['p_data']['result']=='Rückruf Testbetrieb'
    if kind=='offers':assert data['p_action']=='offer' and data['p_data']['amount_cents']=='23020'
  if kind=='note':assert data['p_action']=='note' and data['p_data']['note']=='Kundenwunsch 660'
  if kind in ('request','contacted','offers'):
   for name,value in dict(title='Renovierung',region='Bonn',description='Trockenbau',result='Rückruf Testbetrieb',reference='AN-660',date='2026-01-03',amount='230.20',source_note='Angebot per Post').items():
    field=f.locator('[name=w_'+name+']')
    if field.count():field.fill(value)
   for name in ['candidate','channel','basis']:
    field=f.locator('[name=w_'+name+']')
    if field.count():field.select_option(index=1)
   f.locator('[name=w_confirmed]').check()
   assert f.evaluate('x=>x.reportValidity()')
  if kind=='waiting':assert data['p_action']=='waiting' and data['p_due']=='2027-01-20' and data['p_note']=='Kunde · Kundenwunsch 660'
  if kind=='final':assert data['p_kind']=='final' and data['p_expected']=='0' and data['p_data']
  if kind=='document':
   assert data['p_kinds']==['service_evidence'] and data['p_confirm']
   assert ev("()=>!orderDocOpen&&!!document.querySelector('#gw-action-toast')")
  assert not errors,errors
  print('PASS',kind,record['op'])
finally:
 b.close();pw.stop()
