"""Follow two real case links and reload a versioned draft. Synthetic responses only."""
from pathlib import Path
assert __debug__
exec(Path('integration/fixture655.py').read_text())
fixture('orders540',"p.locator('#board140 [data-order540]').click()")
try:
 p.set_default_timeout(7000)
 ev("""()=>{
 const fn=window.fetch
 const job='11111111-1111-4111-8111-111111111111',doc='22222222-2222-4222-8222-222222222222'
 window.calls670=[]
 const rows=[]
 window.fetch=async (url,opt)=>{
  const reply=x=>new Response(JSON.stringify(x))
  const key=url.split('/').pop(),d=JSON.parse(opt.body||'{}')
  calls670.push([key,d])
  if(key==='gw-v2'){
   if(d.data?.op==='summary')return reply({cases:1})
   if(d.data?.op==='case')return reply({job:{id:d.data.payload.job_id,title:'Auftrag 670',sector:'Malerarbeiten',region:'Neuwied',description:'Innenausbau',kind:'request'},work:{priority:'normal',stage:'new'},tasks:[],notes:[],history:[],checks:[],capacity:[],companies:[],firms:[],items:[],runs:[],total:0,candidates:[]})
   if(d.data?.op==='request')return reply({legacy:true})
   return reply([])
  }
  if(key==='gw_erp_workspace_read')return reply({data:{counts:{tasks:0,offers:0,documents:0,invoices:0,support:0,journal:0},work:{},offers:[],events:[]}})
  if(key==='gw_post29')return reply({messages:[],files:[],owner:true})
  if(key==='gw_erp_case_data')return reply({locked:true})
  if(key==='gw_erp_case_numbers')return reply({[job]:{order_number:'AU-2027-000670',inquiry_number:'AN-2027-000670'}})
  if(key==='gw_erp_order_docs')return reply({draft_only:true,rows})
  if(key==='gw_ops390'&&d.op==='inbox')return reply({rows:[{job,step:1,label:'Rückfrage',path:'owner',due:'2027-01-03'}]})
  if(key==='gw_erp_order_doc_batch')return reply({recorded:true,draft_only:true,external_action:false,documents:[{document_id:doc,revision:'1'}]})
  if(key==='gw_erp_order_doc_open'){rows.push({numbers:{order_number:'AU-2027-000670'},draft_only:true,document_id:d.p_doc,job_id:d.p_job,revision:d.p_expected,title:'Testfassung 670',body:'Interne Fassung',kind:'order_confirmation',state:'draft'});return reply(rows[0])}
  return fn(url,opt)
 }
 const show=render
 render=async(...args)=>{try{return await show(...args)}catch(e){window.issue670=e.stack;throw e}}
 }""")
 def finish(where):
  p.wait_for_function('()=>!busy')
  assert ev("""tab=>opsCase==='11111111-1111-4111-8111-111111111111'&&erpCaseTab===tab&&
    document.querySelector('.gw-case-window')?.innerText.includes('AU-2027-000670')""",where),ev("()=>[opsCase,erpCaseTab,window.issue670,document.querySelector('#app').innerText.slice(-130)]")
 p.locator('#board140 [data-order540]').click()
 q('[data-pick]').wait_for()
 click('case')
 q('[data-do=goto]').first.click()
 finish('overview')
 print('PASS 432')
 ev("()=>launch390('inbox')")
 p.locator('#ops390 [data-do390=case]').click()
 finish('process')
 print('PASS 266')
 ev("()=>erpSwitchCaseTab('documents')")
 generator=p.locator('#gw-order-doc-generator')
 generator.locator('summary').first.click()
 generator.locator('[name=kind_order_confirmation]').check()
 generator.locator('.direct400 summary').click()
 generator.locator('[name=confirm_doc]').check()
 generator.get_by_text('Fassung in der Akte öffnen',exact=True).click()
 finish('documents')
 assert p.locator('#gw-order-doc-preview h1').inner_text()=='Testfassung 670'
 assert ev("""()=>orderDocOpen?.title==='Testfassung 670'&&orderDocOpen.job_id===opsCase&&orderDocOpen.revision==='1'&&
 calls670.some(([k,v])=>k==='gw_erp_order_doc_batch'&&v.p_confirm&&v.p_job===opsCase&&v.p_kinds.join()==='order_confirmation')""")
 assert not errors,errors
 print('PASS 81')
finally:
 b.close();pw.stop()
