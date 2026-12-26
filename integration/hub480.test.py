"""Offline release checks. No actual sessions, letters or ad accounts."""
from pathlib import Path
exec(Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0])
p.on('dialog',lambda d:d.accept())
p.set_default_timeout(4500)
ev("""()=>{
 ownerSessionCheck=async()=>{}
 window.log480=[]
 const message={id:'a',job:'j',subject:'Anfrage AN-1',kind:'in',state:'Eingang',address:'test@example.org',created:'2026-12-01'}
 const job={id:'j',title:'Kundenanfrage',region:'Koblenz',text:'Fassade 80 m² 35,00 €'}
 const lot={id:'lot',job:'j',title:'Gewerk',trade:'Bau',region:'Koblenz',deadline:'2026-12-30',bids:[{partner:'p',state:'Angebot',prices:[5000],total:10000,valid:'2027-01-01',name:'Test'}],lines:[{qty:2,unit:'m',name:'Leistung'}]}
 const board={rev:2,state:{...gwMarketingSeed(),channels:[{id:'g',name:'Google Ads'}],ads:[{id:'123',name:'Fassade',channel:'g',status:'Online',external:'AD-02'}],leads:[],costs:[]},cases:[{id:'j',ad:'123',created:'2026-12-01',inquiry:'AN-1',ord:'AU-1'}]}
 window.fetch=async(url,o)=>{
 const d=JSON.parse(o.body||'{}'),k=url.split('/').pop()
 log480.push([k,d])
 const resp=x=>new Response(JSON.stringify(x))
 if(k==='gw_marketing_board'){
 if(d.p_state){board.state=d.p_state;board.rev++}return resp(board)}
 if(k==='gw_hub480'){
 if(d.op==='detail')return resp({test_only:true,body:'Rückfrage <img src=x>',people:[],notes:[]})
 if(d.op==='receive')return resp({test_only:true,msg:'a'})
 return resp({test_only:true,today:'2026-12-26',linked:[],notes:[],pending:[],clock:{},queue:[]})}
 if(k==='gw_desk220')return resp({test:true,rows:d.p.section==='mail'?[message]:[lot]})
 if(k==='gw_tender55')return resp({jobs:[job],lots:[lot],partners:[{partner:'p',verified:true,account:true,trade:'Bau',valid:'2027-01-01',slots:2,region:'Koblenz',name:'Test'}]})
 if(k==='gw_finance100')return resp({test_only:true,rows:[{job:'j',num:'GW-01',state:'sent',gross:10000,credit:2000,paid:9500}]})
 if(k==='gw_ops390')return resp({rows:[]})
 if(k==='gw_post29')return resp({id:'b'})
 return resp({})
 }
}""")
q=lambda sel:p.locator('#hub480 '+sel)
def wait():
 p.wait_for_function("()=>document.querySelector('#hub480:not([aria-busy])')")
 assert not errors,errors
def click(k,v=None):
 q('[data-do480="'+k+'"]'+(('[data-value="'+v+'"]') if v else '')).first.click()
 wait()
def submit(k):
 q('[data-form480='+k+'] button:not([type])').first.click()
 wait()
def layout():
 return ev("""()=>{
 const root=document.querySelector('#hub480'),issues=[]
 for(const n of root.querySelectorAll('main,header,input,select,button,textarea,label,article,nav,form,.bar480')){
 if(!n.getClientRects().length||n.closest('.table480'))continue
 const r=n.getBoundingClientRect()
 if(r.width>0&&(r.left<-1||r.right>innerWidth+1||n.scrollWidth>n.clientWidth+2&&n.tagName!=='INPUT'))issues.push(n.tagName+' '+n.className+' '+n.innerText.slice(0,20))
 }
 const buttons=[...root.querySelectorAll('button')].filter(n=>n.getClientRects().length&&!n.closest('.table480'))
 for(let i=0;i<buttons.length;i++)for(let j=i+1;j<buttons.length;j++){
 const a=buttons[i].getBoundingClientRect(),b=buttons[j].getBoundingClientRect()
 if(Math.min(a.right,b.right)-Math.max(a.left,b.left)>1&&Math.min(a.bottom,b.bottom)-Math.max(a.top,b.top)>1)
 issues.push([buttons[i].textContent,buttons[j].textContent])
 }
 return issues
 }""")
p.locator('#board140 [data-start480=home]').click()
wait()
assert '80,00' in q('main').inner_text(),(q('output').inner_text(),errors)
for width in [1366,1024,768,390,320]:
 p.set_viewport_size(dict(width=width,height=820))
 for page in ['home','market','lots','draft','mail','flow']:
  click('page',page)
  assert not layout(),(page,width,layout())
p.set_viewport_size(dict(width=1200,height=900))
click('page','market')
q('details summary').first.click()
q('[name=file]').set_input_files({'name':'test.csv','mimeType':'text/csv','buffer':b'Date,Ad ID,Cost\n2026-12-20,AD-02,24.10'})
submit('costs')
assert '24,10' in q('#preview480').inner_text(),q('output').inner_text()
click('commit')
assert '24,10' in q('main').inner_text()
click('page','lots')
click('lv')
assert q('[name=name0]').input_value()=='Leistung'
q('[name=source]').fill('Fassade 80 m² 35,00 €')
click('extract')
assert q('[name=qty0]').input_value()=='80'
assert q('[name=price0]').input_value()=='35.00'
click('rank')
q('[name=partners]').check()
q('[name=confirmed]').check()
submit('draft')
assert ev("log480.some(([k,d])=>k==='gw_tender55'&&d.p_op==='publish'&&d.p_data.lines[0].name==='Fassade')"),q('output').inner_text()
assert ev("""()=>{
 const l=[{qty:'3.125',unit:'m²',name:'Änderung A & B',price:'35.33'}]
 return readLV480(logic480.write(l,'Test','84'))[0].name===l[0].name
}""")
click('page','mail')
click('message','a')
assert not q('#message480 img').count()
q('#message480 summary').first.click()
click('forward')
assert q('[data-form480=reply] [name=address]').input_value()==''
click('reply')
q('[data-form480=reply] [name=confirmed]').check()
submit('reply')
assert ev("log480.some(([k,d])=>k==='gw_post29'&&d.p_op==='out'&&d.p_data.parent==='a')")
q('summary').first.click()
q('[data-form480=eml] input[type=file]').set_input_files({'name':'test.eml','mimeType':'message/rfc822','buffer':b'From: Test <test@example.org>\r\nSubject: AN-1\r\nMessage-ID: <gw-1@test.example>\r\n\r\nTestnachricht'})
q('[data-form480=eml] [name=confirmed]').check()
submit('eml')
assert ev("log480.some(([k,d])=>k==='gw_hub480'&&d.op==='receive'&&d.p.body.includes('Testnachricht'))"),q('output').inner_text()
assert not ev("log480.some(([k])=>k.includes('zoho'))")
# Feed a real isolated PostgreSQL installation through the original browser API signatures.
import subprocess,json
db=subprocess.Popen(['node','integration/hub480.test.mjs','--bridge'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
try:
 job=json.loads(db.stdout.readline())['id']
 def sql(v):
  db.stdin.write(json.dumps(v)+'\n');db.stdin.flush()
  result=json.loads(db.stdout.readline())
  assert 'error' not in result,result
  return result
 p.expose_function('sql480',sql)
 q('[data-do480=exit]').click()
 ev("""job=>{
  const native=window.fetch
  window.fetch=async (url,o)=>{
   const key=url.split('/').pop(),d=JSON.parse(o.body||'{}')
   if(key==='gw_marketing_board'||key==='gw_finance100'||key==='gw_hub480'||key==='gw_post29'||key==='gw_desk220'&&d.p.section==='mail')return new Response(JSON.stringify(await sql480({key,d})))
   if(key==='gw_tender55')return new Response(JSON.stringify({jobs:[{id:job,title:'Lokal'}],lots:[],partners:[]}))
   return native(url,o)
  }
 }""",job)
 p.locator('[data-gw-group="Meine Zentrale"] summary').hover()
 p.locator('[data-gw-group="Meine Zentrale"] [data-start480=mail]').click()
 wait()
 q('summary').first.click()
 f=q('[data-form480=manual]')
 for name,value in [('ref','fixture480'),('subject','Rückfrage ANF-123'),('address','test@example.org'),('body','Abgleich zu Prüfpositionen')]:
  f.locator('[name='+name+']').fill(value)
 f.locator('[name=confirmed]').check()
 submit('manual')
 assert 'Abgleich zu Prüfpositionen' in q('main').inner_text(),q('output').inner_text()
 q('#message480 summary').first.click()
 q('[data-form480=reply] [name=confirmed]').check()
 submit('reply')
 assert 'Entwurf' in q('main').inner_text(),q('output').inner_text()
 click('reload')
 assert 'Entwurf' in q('main').inner_text()
 result=sql({'key':'gw_desk220','d':{'op':'read','p':{'section':'mail','offset':0}}})
 assert len(result['rows'])==2 and result['rows'][0]['parent']==result['rows'][1]['id']
 click('page','flow')
 q('summary').first.click()
 f=q('[data-form480=source]')
 f.locator('[name=job]').select_option(job)
 f.locator('[name=ad]').select_option(job)
 f.locator('[name=note]').fill('Interne Testzuordnung')
 f.locator('[name=confirmed]').check()
 submit('source')
 assert 'Testquelle gespeichert' in q('output').inner_text(),q('output').inner_text()
 click('page','market')
 assert '297,50' in q('main').inner_text() and '277,50' in q('main').inner_text(),q('main').inner_text()
 print('PASS R480 · sidebar → PostgreSQL → matched intake → stored reply → reload → attributed payment and balance')
finally:
 db.terminate();db.wait()
ev("()=>ownerClearSession()")
assert not p.locator('#hub480').count()
assert not errors,errors
print('PASS R480 · protected routing, 30 layouts, CSV, LV, testportal, X84, mail, EML and sign-out')
b.close();pw.stop()
