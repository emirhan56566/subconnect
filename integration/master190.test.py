# Local simulated sign-in, intercepted APIs and fake company. No remote writes.
from pathlib import Path
exec(Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0])
p.on('dialog',lambda d:d.accept())
ev("""()=>{
 ownerSessionCheck=async()=>{}
 window.model={company:{issuer:'Muster',regime:'small',tax:'0',address:'Muster 1',taxNumber:'TEST',iban:'DE00'},buyer:{code:'KD-000001',name:'Kunde',address:'Teststraße 2',email:'test@example.org'},supplier:{code:'FB-000001',name:'Firma',billing:'Büro 3'},numbers:{order_number:'TEST'}}
 window.fetch=async(url,o)=>{
 const {op,p}=JSON.parse(o.body)
 const list={context:model,rows:[{kind:'company',code:'COMPANY',rev:1,data:model.company}]}
 if(op==='save')model.company=p.data
 return new Response(JSON.stringify(op==='save'?{saved:true,code:'COMPANY'}:op==='list'?list:model))
 }
}""")
p.locator('[data-gw-group=Stammdaten] summary').click()
p.get_by_text('🏢 Mein Unternehmen',exact=True).click()
p.locator('#master190 input[name=issuer]').fill('Testfirma')
p.locator('#master190 button[type=submit]').click()
p.locator('#master190 output').filter(has_text='Gespeichert').wait_for()
assert ev('model.company.issuer')=='Testfirma'
for w in (320,390,768,1024,1440):
 p.set_viewport_size({'width':w,'height':780})
 assert ev("document.querySelector('#master190').scrollWidth<=document.querySelector('#master190').clientWidth+1"),w
p.locator('#master190 header button').click()
ev("""async()=>await f100Show({job:'test',payer:'buyer',today:'2026-12-24',plan:50000,bill:{state:'draft',doc:{},paid:0,credit:0,gross:0},history:[]})""")
field=lambda k:p.locator('#finance100 [data-field='+k+']').first
assert field('issuer').input_value()=='Testfirma'
assert field('destination').input_value()=='Teststraße 2'
assert field('number190').input_value()=='KD-000001'
assert field('number190').evaluate('e=>e.readOnly')
assert field('price').input_value()=='500.00'
assert field('tax').input_value()=='0'
p.locator('.check190 select').select_option('supplier')
assert field('destination').input_value()=='Büro 3'
assert field('number190').input_value()=='FB-000001'
assert ev("defaults190({today:'2026-12-24',payer:'buyer',plan:59500},{...model,company:{regime:'regular',tax:'19'}}).lines[0].price")=='500.00'
assert not errors,errors
print('PASS · company, 5 widths, contacts, payer switch, tax 0/19, immutable number')
b.close();pw.stop()
