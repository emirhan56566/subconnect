"""Authenticated local dispatch checks for list actions."""
from pathlib import Path
assert __debug__
exec(Path('integration/fixture655.py').read_text())
fixture('orders540',"p.locator('#board140 [data-order540]').click()")
src=Path('integration/close170.test.py').read_text()
row=src[src.index(" const id='00000000"):src.index(' }"""')].replace('00000000-0000-4000-8000-000000000001','11111111-1111-4111-8111-111111111111')
try:
 ev("""()=>{
 const fn=window.fetch
 window.writes660=[]
 window.fetch=async (url,opt)=>{
  const reply=x=>new Response(JSON.stringify(x))
  if(url.endsWith('gw_erp_case_numbers'))return reply({[fixture170.id]:{order_number:'TEST'}})
  if(url.endsWith('gw_erp_case_list_dispose')){
   writes660.push(JSON.parse(opt.body))
   return reply({recorded:true,external_action:false,hard_deleted:false})
  }
  return fn(url,opt)
 }
 const show=render
 window.calls660=[]
 render=async(...a)=>{
  calls660.push({job:opsCase,tab:erpCaseTab,quick:gwQuickMode,filter:opsFilter,copy:gwDuplicateDraft?.title})
  return show(...a)
 }
 }""")
 for key in ['gw_list_open','case_invoice_shortcut','gw_quick_open','gw_list_duplicate','gw_list_export','gw_list_archive']:
  ev("""()=>{opsCase='';opsTab='orders';view='operations';gwQuickClear();gwManualKind='';gwDuplicateDraft=null;calls660.length=0
  """+row+"}")
  def click():ev("k=>document.querySelector('[data-action='+k+']').click()",key)
  if key=='gw_list_export':
   with p.expect_popup(timeout=5000) as popup:click()
   page=popup.value
   assert 'Malerarbeiten' in page.locator('body').inner_text() or 'TEST' in page.locator('body').inner_text()
   page.close()
  else:click()
  p.wait_for_function('()=>!busy',timeout=6500)
  first=ev('()=>calls660[0]')
  print(key,first,flush=True)
  if key in ['gw_list_open','case_invoice_shortcut','gw_quick_open']:
   assert first['job']==ev('fixture170.id')
   assert first['tab']==('finance' if key=='case_invoice_shortcut' else 'overview')
   if key=='gw_quick_open':assert first['quick']=='task'
  if key=='gw_list_duplicate':assert first['copy'].endswith('(Kopie)')
  if key=='gw_list_archive':
   assert ev("()=>writes660.length===1&&writes660[0].p_action==='archive'&&writes660[0].p_job===fixture170.id&&writes660[0].p_reason==='Interne Prüfung'")
 assert not errors,errors
 print('PASS six list actions with current owner lease')
finally:
 b.close();pw.stop()
