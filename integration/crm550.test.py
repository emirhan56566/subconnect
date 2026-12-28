"""R550 test. Simulated owner, synthetic customers and local browser downloads."""
from pathlib import Path
src=Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0]
exec(src.replace("('erp.html',","('kunden.html','r550-online.html','erp.html',").replace("#gw-sidebar,#board140","#crm550,[data-crm550],#gw-sidebar,#board140"))
p.set_default_timeout(6000)
ev("""()=>{
 const upstream=window.fetch
 const d={name:'Test AG',category:'Geschäft',segment:'A',people:[],sites:[],email:'test@example.invalid'}
 const rows=['KD-1','KD-2'].map(code=>({d,code,root:code,rev:1,orders:1,reminders:1,due:'2026-12-27'}))
 const history=[],today='2026-12-27'
 window.writes550=[]
 window.fetch=async(url,opt)=>{
 if(!url.endsWith('gw_crm550'))return upstream(url,opt)
 const {op,p}=JSON.parse(opt.body),res=x=>new Response(JSON.stringify(x))
 if(op==='list'||op==='export')return res({today,rows,job:p.job?{id:p.job,number:'AU-1',title:'Haus',code:'KD-1',linked:true}:null})
 if(op==='detail')return res({today,code:p.code,available:[{id:'jj',title:'Muster',number:'AU-2'}],members:rows.filter(r=>r.root===p.code),value:{orders:1,budget:70000,known:1,bills:0},jobs:[{id:'xx',numbers:{order_number:'AU-1'},title:'Haus',region:'Köln',active:true}],history,matches:p.code==='KD-1'&&rows[1].root===rows[1].code?[{code:'KD-2',name:'Test AG',reasons:['Name']}]:[]})
 writes550.push({op,p})
 if(op==='save'){rows.push({code:'KD-3',root:'KD-3',rev:1,d:p.d,orders:0});return res({code:'KD-3',saved:1})}
 if(op==='note')history.push({...p,id:'01',at:'2026-12-27T00:00:00Z'})
 if(op==='done')history[0].done='2026-12-27T13:00:00Z'
 if(op==='merge')rows[1].root=p.code
 if(op==='preview')return res({result:[{row:1,skip:false},{row:2,skip:true,duplicates:['KD-1']}]})
 return res({saved:1})
 }
}""")
p.on('dialog',lambda dialog:dialog.accept())
q=lambda s:p.locator('#crm550 '+s)
def ready():
 p.wait_for_function("()=>!document.querySelector('#crm550[aria-busy]')")
def click(act):
 q('[data-c550='+act+']').first.click()
 ready()
def submit():
 q('form button:not([type=button])').first.click()
 ready()
def fit(name):
 for w in (320,375,430,768,1024,1440):
  p.set_viewport_size(dict(width=w,height=880))
  assert ev("""()=>['#crm550','#crm550 .body540'].every(s=>{let e=document.querySelector(s);return e.scrollWidth<=e.clientWidth+1})"""),(name,w)
  if os.getenv('GW_SCREEN') and w in (375,1440):p.screenshot(path='helper/crm'+name+str(w)+'.png')
 assert not errors,errors
p.locator('#board140 [data-crm550]').click()
q('[data-c550=open]').first.wait_for()
fit('list')
q('[name=q]').fill('KD-1');submit()
assert q('.line550').count()==1
click('quick');click('new')
q('input[name=name]').fill('Muster "123"; <privat>')
q('[name=category]').select_option('Privat')
q('[name=segment]').select_option('Neukunde')
click('add')
q('fieldset input[name=name]').fill('Max')
q('fieldset input[name=phone]').fill('+49123456')
q('[data-key=sites]').click()
q('fieldset input[name=address]').fill('Musterstraße 1')
fit('edit')
submit()
q('[data-c550=note]').wait_for()
assert ev("()=>writes550[0].p.d.people[0].name==='Max'&&writes550[0].p.d.sites[0].address==='Musterstraße 1'")
assert '<privat>' in q('.title540').inner_text()
click('note')
q('textarea').fill('Rückruf gewünscht')
q('[name=due]').fill('2026-12-27')
submit()
click('done')
assert 'Erledigt' in q('.timeline540').inner_text()
click('list');click('open')
fit('detail')
q('[name=order]').select_option('jj');submit()
assert ev("()=>writes550.at(-1).op==='link'&&writes550.at(-1).p.job==='jj'")
click('compare')
q('[name=confirm]').fill('KD-2')
q('[name=body]').fill('Musterabgleich')
submit()
assert ev("()=>writes550.at(-1).op==='merge'&&writes550.at(-1).p.source==='KD-2'")
assert 'Zusammengeführt' in q('details').inner_text()
click('list')
with p.expect_download() as download:click('export')
s=Path(download.value.path()).read_text()
assert "'+49123456" not in s and 'Hauptnummer' in s
assert ev("""()=>{const d={name:'=TEST()',phone:'+4912',address:'Zeile 1\\n"Zeile 2";Test',people:[],sites:[]}
const csv=csv550([{code:'1',root:'1',d}]),[out]=parse550(csv)
return csv.includes("'=TEST()")&&csv.includes("'+4912")&&out.name===d.name&&out.phone===d.phone&&out.address===d.address}""")
click('csv')
q('input[type=file]').set_input_files({'name':'test.csv','mimeType':'text/csv','buffer':'Name;Klasse\nMuster;A\nTest AG;B'.encode()})
submit()
assert '1 neu' in q('[data-preview]').inner_text()
fit('preview');click('import')
assert ev("()=>writes550.at(-1).op==='import'&&writes550.at(-1).p.skip[1]")
click('exit')
ev("()=>{route550=true;landing550()}")
q('.line550').first.wait_for()
ev('()=>ownerClearSession()')
assert not p.locator('#crm550').count()
assert not errors,errors
b.close();pw.stop()
print('PASS R550 · login guard, list, filters, contacts, sites, notes, reminder, merge, CSV, logout, 6 widths')

