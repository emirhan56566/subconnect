"""Reproduce the observed button dispatch with complete local read responses."""
from pathlib import Path
assert __debug__
exec(Path('integration/fixture655.py').read_text())
fixture('orders540',"p.locator('#board140 [data-order540]').click()")
try:
 p.set_default_timeout(6000)
 ev("""()=>{
 const fn=window.fetch
 window.log670=[]
 window.fetch=async (url,opt)=>{
  const reply=x=>new Response(JSON.stringify(x))
  const key=url.split('/').pop(),d=JSON.parse(opt.body||'{}')
  log670.push([key,d])
  if(key==='gw-v2'){
   if(d.action==='team')return reply([])
   if(d.data?.op==='companies')return reply({items:[],total:0,page:1})
   if(d.data?.op==='summary')return reply({cases:1})
  }
  if(key==='gw_erp_case_worklist')return reply({items:[],total:0,page:1,traffic_counts:{red:0},scope:d.p_scope})
  if(key==='gw_owner_cockpit_overview')return reply({mode:'staging_read_only',as_of:'2026-12-30',people:{customer_profiles:674},quality:{},contracts:{},privacy:{},finance:{manual_send_enabled:false,provider_verified_billing:false},mail:{},gates:{production_release:false}})
  if(key==='gw_finance100')return reply({test_only:true,rows:[]})
  if(key==='gw_owner_actions_overview')return reply({unlocked:false,events:[]})
  if(key==='gw_marketing_board')return reply({rev:1,state:gwMarketingSeed(),cases:[]})
  if(key==='gw_erp_management_read')return reply({test_only:true,data:[]})
  if(key==='gw_work27')return reply({cases:[],reminders:[],team:[],layout:{},checks:[],queue:0,files:0,questions:0,invites:0})
  if(key==='gw_erp_partner_master_read')return reply({internal_only:true,job_id:null,rows:[{name:'Firma 670',id:d.p_master,case_count:1}],links:[]})
  return fn(url,opt)
 }
 }""")
 def dispatch(action,id=''):
  ev("""([action,id])=>{
   const b=document.createElement('button');b.dataset.action=action;b.dataset.id=id
   document.getElementById('app').append(b);log670.length=0;b.click()
  }""",[action,id])
  p.wait_for_function('()=>!busy')
  return p.locator('#app').inner_text()
 for key,action,id,expected in [(244,'ops_due','','due'),(246,'ops_traffic','red','red'),(248,'owner_cases_nav','','all'),(236,'gw_manual_cancel','','all')]:
  if key==236:ev("async()=>{gwManualKind='request';await render()}")
  text=dispatch(action,id)
  assert ev("""f=>log670.some(([k,v])=>k==='gw_erp_case_worklist'&&v.p_filter===f&&v.p_scope==='inquiries'&&v.p_page===1)&&
    !gwManualKind&&!!document.querySelector('.gw-list-page')""",expected),(key,text[-300:])
  print('PASS',key)
 text=dispatch('ops_tab','overview')
 assert 'Kundenprofile' in text and '674' in text,text[-300:]
 print('PASS 245')
 text=dispatch('owner_approval_nav')
 assert p.locator('[data-ledger]').count() and 'Rechnungen' in text,text[-350:]
 print('PASS 247')
 ev("async()=>{erpOpenApp('erp_marketing');await render()}")
 text=p.locator('#app').inner_text()
 assert 'Kampagnen & Anzeigen' in text,text[-300:]
 print('PASS 281')
 ev("""async()=>{erpOpenApp('companies');gwMasterScope='directory';gwMasterId='30000000-0000-4000-8000-000000000003';await render()}""")
 assert 'Firma 670' in p.locator('#app').inner_text() and ev("()=>log670.some(([k,d])=>k==='gw_erp_partner_master_read'&&d.p_master===gwMasterId)"),p.locator('#app').inner_text()[-300:]
 print('PASS 324')
 ev("""()=>{document.querySelector('#app').innerHTML='<gw-hub></gw-hub>'}""")
 p.locator('gw-hub [data-a=reload]').first.wait_for()
 ev("()=>{log670.length=0;document.querySelector('gw-hub [data-a=reload]').click()}")
 p.locator('gw-hub [data-a=reload]').first.wait_for()
 assert ev("()=>log670.some(([k,d])=>k==='gw_work27'&&d.p_op==='overview')&&!document.querySelector('gw-hub [role=alert]')"),p.locator('gw-hub').inner_text()[:250]
 print('PASS 219')
 ev("""()=>{profile={owner:false,staff_role:'staff'};view='staff';erpStaffPage='due';gwSidebarSync()}""")
 text=dispatch('erp_staff_app','home')
 assert ev("()=>erpStaffPage==='home'&&log670.some(([k,d])=>k==='gw-v2'&&d.data.op==='my_tasks')") and 'Meine' in text,text[-260:]
 assert not errors,errors
 print('PASS 229')
finally:
 b.close();pw.stop()
