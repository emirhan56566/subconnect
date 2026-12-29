"""Hosted build, synthetic owner session, no external traffic. Phase definitions from R550."""
from pathlib import Path
src=Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0]
exec(src.replace("('erp.html',","('prozessfristen.html','r560-online.html','erp.html',").replace("#gw-sidebar,#board140","#queue560,[data-queue560],#gw-sidebar,#board140"))
p.set_default_timeout(6500)
ev("""()=>{
 const upstream=window.fetch,id="11111111-1111-4111-8111-111111111111"
 const defs=DEFS
 window.fetch=async (url,opt)=>{
 if(!url.endsWith('gw_guide560'))return upstream(url,opt)
 const {p_job}=JSON.parse(opt.body)
 return new Response(JSON.stringify(p_job?{job:id,trade:'Trockenbau',tasks:[{step:'contact',title:'Rückruf',before:['Vorgespräch'],due:'2020-03-01'}],sections:{extra:{status:'draft',data:{catalog:'Trockenbau',answers:{Trockenbau:{0:{answer:'50 m²',question:'Fläche?',status:'estimated'}}}}},contact:{status:'applied'}}}:{today:'2026-12-29',rows:[{id,title:'Test',numbers:{order_number:'AU-1'},level:2,due:'2020-03-01',label:'Rückruf',step:'contact',source:'Aufgabe'}]}))
 }
 window.setup560=async()=>{
 opsCase=id;opsTab='orders'
 const d={job_id:id,steps:defs.map(([key,phase_no,tab,mode,title,phase_title],i)=>({key,ord:i+1,phase_no,tab,mode,title,phase_title,done:i<2,eligible:i<2,guide:'Testhinweis',hash:'test'})),phase_count:10,open_tasks:1,overdue_tasks:1,documents:[],quality:{},workbench:{fields:{customer_review:[['person','Ansprechpartner','text']]},intake:{editable:true},contact:{},lv:{positions:[]},tasks:[],support:[],reviews:{},contacts:[],offers:[],candidates:[]},callDrafts:{customer_review:{status:'review',data:{person:'Testperson'}}}}
 d.ledger100={job:id,ready:false,checked:false,settled:false,bill:null,finished:false,blocked:false}
 f100Project(d,d.ledger100)
 await load560(d,{id})
 gwProcessCurrent=d
 window.testGuide=d
 document.querySelector('#app').innerHTML='<div data-erp-case-section="process">'+gwProcessPanel(d)+'</div>'+gwWorkEditors(d)
 }
}""".replace('DEFS','''[["request",1,"overview","auto","Anfrage erfasst","Anfrageeingang"],["inquiry_number",1,"overview","auto","Anfragenummer vergeben","Anfrageeingang"],["contact",1,"customer","auto","Kontaktdaten aufgenommen","Anfrageeingang"],["customer_review",2,"customer","manual","Kundendaten geprüft","Anfrageprüfung"],["scope_review",2,"scope","manual","Leistungsumfang geklärt","Anfrageprüfung"],["budget_review",2,"budget","manual","Budget und Termine geklärt","Anfrageprüfung"],["lv_created",2,"scope","auto","Leistungsverzeichnis erstellt","Anfrageprüfung"],["lv_review",2,"scope","manual","Leistungspositionen auf Vollständigkeit geprüft","Anfrageprüfung"],["lv_customer",2,"scope","manual","Kundenanforderungen bestätigt","Anfrageprüfung"],["lv_approved",2,"scope","manual","Leistungsverzeichnis intern freigegeben","Anfrageprüfung"],["candidates",3,"partners","auto","Geeignete Fachbetriebe erfasst","Fachbetriebsrecherche"],["qualification_review",3,"partners","manual","Qualifikationen geprüft","Fachbetriebsrecherche"],["capacity",3,"partners","auto","Verfügbarkeit bestätigt","Fachbetriebsrecherche"],["contacted",4,"partners","auto","Kontaktaufnahme dokumentiert","Kontaktaufnahme"],["response",4,"communication","manual","Rückmeldungen dokumentiert","Kontaktaufnahme"],["offers",4,"offers","auto","Angebot hinterlegt","Kontaktaufnahme"],["compare",5,"offers","manual","Angebote verglichen","Angebotsvergleich & Auswahl"],["decision",5,"offers","manual","Kundenentscheidung dokumentiert","Angebotsvergleich & Auswahl"],["order_number",6,"overview","auto","Auftragsnummer vergeben","Auftrag & Verträge"],["contract_review",6,"contracts","manual","Vertragsgrundlagen geprüft","Auftrag & Verträge"],["fee",6,"contracts","auto","Vergütung geplant","Auftrag & Verträge"],["schedule",7,"budget","manual","Termine abgestimmt","Auftragsbegleitung"],["monitor",7,"communication","manual","Leistungsfortschritt dokumentiert","Auftragsbegleitung"],["support",7,"support","manual","Offene Supportfälle geklärt","Auftragsbegleitung"],["success",8,"communication","manual","Vermittlungserfolg bestätigt","Leistungsabschluss"],["proof",8,"documents","auto","Abschlussnachweise vorhanden","Leistungsabschluss"],["invoice",9,"finance","auto","Rechnung generiert","Rechnung & Zahlung"],["approval",9,"finance","auto","Rechnung freigegeben","Rechnung & Zahlung"],["sent",9,"finance","auto","Testversand dokumentiert","Rechnung & Zahlung"],["paid",9,"finance","auto","Zahlung vollständig erfasst","Rechnung & Zahlung"],["commission",9,"finance","manual","Provision kontrolliert","Rechnung & Zahlung"],["tasks",10,"tasks","auto","Keine offenen Pflichtaufgaben","Endgültiger Abschluss"],["report",10,"documents","auto","Abschlussdokumentation erstellt","Endgültiger Abschluss"],["internal_stage",10,"overview","auto","Interne Bearbeitung beendet","Endgültiger Abschluss"],["closed",10,"overview","closure","Abschlussprüfung bestätigt","Endgültiger Abschluss"]]'''))
p.locator('#board140 [data-queue560]').click()
p.locator('#queue560 [data-pick560]').wait_for()
assert 'Sofort klären' in p.locator('#queue560').inner_text()
p.locator('#queue560 [data-close]').click()
ev('setup560()')
assert ev("""()=>testGuide.steps.length===36&&steps560(testGuide).complete&&gwProcessPhases(testGuide).reduce((a,p)=>a+p.total,0)===35""")
assert ev("()=>oldTrades().every((t,i)=>trade560({trade560:t})[0]===t)&&oldTrades().length===18")
assert ev("()=>catalog560(testGuide,{extras:{Trockenbau:[]}})==='Trockenbau'")
assert ev("()=>testGuide.steps.every(x=>erpCaseSections.some(t=>t[0]===gwStepDestination(x)[0]))")
assert '50 m²' in p.locator('.trade560').text_content()
assert 'Vorgespräch' in p.locator('#gw-work-step-contact').inner_text()
assert 'Im ERP gespeichert' in p.locator('#gw-work-step-contact').inner_text()
p.locator('[data-filter560=late]').click()
assert p.locator('[data-line560]:visible').count()==2
p.locator('[data-filter560=all]').click()
assert p.locator('[data-line560]:visible').count()==35
for w in (320,375,430,768,1024,1440):
 p.set_viewport_size(dict(width=w,height=880))
 assert ev("""()=>[...document.querySelectorAll('.guide560,.advice560,.next560,[data-line560]')].every(e=>e.scrollWidth<=e.clientWidth+1)"""),w
 if os.getenv('GW_SCREEN') and w in (375,1440):p.locator('.guide560').screenshot(path='helper/guide'+str(w)+'.png')
for i in range(35):
 p.locator('[data-line560] [data-go560]').nth(i).click()
 assert ev("i=>!!document.getElementById('gw-work-step-'+keys560[i])",i),(i,errors)
assert p.locator('#gw-review-customer_review').count()==1
p.locator('.guide560 [data-queue560]').click()
p.locator('#queue560 [data-pick560]').click()
p.locator('#gw-work-step-contact').wait_for()
assert ev("""()=>{
 const d=structuredClone(testGuide)
 d.steps.forEach(x=>{x.done=true;x.eligible=true})
 d.guide560.tasks=[]
 for(const k of ['budget_review','qualification_review','lv_review'])d.steps.find(x=>x.key===k).done=false
 for(const [name,target] of [['Elektro','qualification_review'],['Trockenbau','lv_review'],['Gebäudereinigung','budget_review']]){
  d.guide560.trade=name
  const root=document.createElement('div')
  root.innerHTML=guide560(d)
  if(root.querySelector('.next560 [data-go560]').dataset.go560!==target)return false
 }
 d.steps.pop()
 return !steps560(d).complete&&guide560(d).includes('unvollständig')&&pct170(d)<100&&guide560({...d,pilot:true})===''
}""")
ev("""()=>{
 const d=testGuide
 d.steps[2].done=true;d.steps[3].eligible=true
 document.querySelector('#app').innerHTML='<div data-erp-case-section="process">'+gwProcessPanel(d)+'</div>'+gwWorkEditors(d)
}""")
p.locator('[data-filter560=all]').click()
p.locator('.guide560 [data-gw-step-target=customer_review]').click()
assert p.locator('#gw-review-customer_review [name=w_person]').input_value()=='Testperson'
assert ev("""()=>{const f=document.querySelector('#gw-review-customer_review form')
 f.elements.w_person.value=' ';return validate560(f,testGuide)===true}""")
assert ev("""()=>{const d=testGuide
 const x=d.steps.find(x=>x.key==='proof')
 if(issues560(d,x).reasons.length<2)return false
 d.steps.forEach(x=>x.done=true);d.finished170=true
 if(pct170(d)!==100||trail560(d).length<36)return false
 d.steps.find(x=>x.key==='settle').done=false
 if(pct170(d)===100||steps560(d).count!==34)return false
 d.steps.find(x=>x.key==='settle').done=true
 d.steps[0].stale=true
 if(pct170(d)===100)return false
 d.steps[0].stale=false
 protocol170(opsCase)
 return true
}""")
with p.expect_download() as dl:p.locator('#protocol170 [data-pdf]').click()
assert dl.value.path().read_bytes().startswith(b'%PDF')
p.locator('#protocol170 [data-exit]').click()
ev("()=>{route560=true;landing560()}")
p.locator('#queue560 [data-pick560]').wait_for()
ev('()=>ownerClearSession()')
assert not p.locator('#queue560').count()
assert not errors,errors
b.close();pw.stop()
print('PASS R560 · 35 checkpoints, 10 phases, 18 trades, direct links, evidence, call, required fields, deadlines, PDF, logout, 6 widths')
