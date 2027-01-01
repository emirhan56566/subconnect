"""Form focus and internal publication with intercepted local portal."""
from pathlib import Path
assert __debug__
s=Path('integration/flow161.test.py').read_text()
s=s[:s.index(' assert not errors,errors')]
s=s.replace("p.locator('gw-assist161 summary').click()", """p.get_by_text('Erstes fehlendes Feld',exact=True).click()
 assert ev("()=>document.activeElement.name==='title'"),ev("()=>document.activeElement.outerHTML.slice(0,100)")
 print('PASS 79')
 p.locator('gw-assist161 summary').click()""")
s=s.replace("const data={jobs:[],partners:[],","""const data={jobs:[{id:'case670',title:'Testauftrag',region:'Koblenz'}],partners:[{partner:'local',name:'Testbetrieb',trade:'Trockenbau',region:'Koblenz',valid:'2099-12-31',slots:1,account:true,verified:true}],""")
s=s.replace("document.querySelector('#app').innerHTML='<gw-tenders55>","""const fn=window.fetch
 window.calls670=[]
 window.fetch=async (url,opt)=>{
  if(url.endsWith('gw_tender55')){
   const x=JSON.parse(opt.body)
   if(x.p_op==='publish'){
    calls670.push(x.p_data)
    data.lots.push({...x.p_data,id:'new670',bids:[]})
   }
  }
  return fn(url,opt)
 }
 document.querySelector('#app').innerHTML='<gw-tenders55>""")
exec(s+"""
 f=p.locator('gw-tenders55 [data-op=publish]')
 f.locator('[name=job]').select_option('case670')
 f.locator('[name=title]').fill('Testlos 670')
 f.locator('.g90-match summary').click()
 f.locator('[name=partners]').check(timeout=3500)
 p.locator('[data-act=previewLot]').click()
 assert 'Testlos 670' in f.locator('[data-preview]').inner_text()
 f.locator('[name=confirmed]').check()
 f.get_by_text('Im Testportal bereitstellen',exact=True).click()
 p.get_by_text('Im Testportal bereitgestellt.',exact=False).wait_for()
 assert ev("()=>calls670.length===1&&calls670[0].job==='case670'&&calls670[0].partners.join()==='local'&&calls670[0].lines[0].name==='Testwand'")
 assert 'Testlos 670' in p.locator('gw-tenders55').inner_text()
 assert not errors,errors
 print('PASS 100 626')
 b.close()
""")
