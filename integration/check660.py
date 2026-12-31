"""Check 180 remaining local traces by operation, target, rejection or state.
Use run660.py for the required additional end-state tests before exporting.
"""
import json,csv,sys
from pathlib import Path
from collections import Counter
assert __debug__
folder=Path(sys.argv[1])
targets={i:(f,key,suite) for i,f,key,suite in json.loads(Path('integration/targets655.json').read_text())}
ids=set(json.loads(Path('integration/open660.json').read_text()))
rows={int(k):v for file in folder.glob('*.json') for k,v in json.loads(file.read_text()).items()}
assert rows.keys()==ids and len(ids)==180,ids^rows.keys()
state='Zustand geprüft'
guard='Eingabesperre geprüft'
rpc='Übergabe geprüft'
scenario='Zusatztest bestanden'
fallback='Fehlerfall geprüft'
checks={}
def record(i,ok,what,kind=state):
 if not ok:print('FAILED',i,what);return
 assert i not in checks,i
 checks[i]=[kind,what]
def text(i):return rows[i]['after']['text']
def fields(i):return dict((x[0],x[1]) for x in rows[i]['after']['fields'])
def change(i):return len(rows[i]['after']['fields'])-len(rows[i]['before']['fields'])
def call(i,url,op=''):
 for event in rows[i]['calls']:
  if event['url']!=url:continue
  try:d=json.loads(event['data'])
  except (KeyError,TypeError,ValueError):d={}
  if not op or op in [d.get(k) for k in ('op','p_op','action')]:return d
 return {}
def op(i,url,key=''):return bool(call(i,url,key))
def dlg(i,key):return rows[i]['after'].get('dialog')==key
def message(i,s,kind=state):record(i,s in text(i),'Anzeige „'+s+'“',kind)
def triggered(i,event):return any(e[0]==event for e in rows[i]['events'])
for i in ids:
 a=rows[i]
 assert 'pageerror' not in a['signals'] and a['id']==i,i
 assert triggered(i,'submit' if targets[i][0] else 'click'),i
for i,name in {31:'note',39:'w_title',70:'confirmed',77:'w_reference',79:'title',81:'confirm_doc',90:'note',99:'job',100:'confirmed',104:'feedback',109:'w_result',127:'note',144:'note',179:'confirmed',573:'reason'}.items():
 record(i,any(k=='invalid' and n==name for k,n,*_ in rows[i]['events']) and not triggered(i,'submit') and not rows[i]['calls'],'Pflichtfeld '+name+' blockiert den Vorgang vor dem Abruf.',guard)
for i,s in {62:'Nur verknüpfte Fachbetriebe',299:'Datei auswählen',305:'Positionen erforderlich',330:'Begründung mit mindestens',353:'Bitte eine Vorlage wählen',354:'Akte manuell wählen',357:'Keine verwertbaren Positionen',358:'Keine verwertbaren Positionen',390:'Begründung mit mindestens',393:'Begründung mit mindestens',398:'Positionen erforderlich',404:'Prüfvermerk ergänzen',406:'Bitte eine Datei',415:'Begründung mit mindestens',624:'Nur verknüpfte Fachbetriebe',626:'Bietervorschau prüfen',627:'Positionen erforderlich',660:'Einen anderen freigegebenen Mitarbeiter'}.items():message(i,s,guard)
for i,s in {154:'So gehst du vor',228:'Globale Schnellsuche',250:'Inhaberzugang · Sicherheit',251:'Wo wird Hilfe benötigt?',262:'Entwurf gelöscht',278:'Änderungsverlauf',284:'Lokale Vorlage',295:'Regelbasierte Erkennung',297:'Leistungsverzeichnis',303:'Vorlage eingefügt',315:'Neuer Eintrag',319:'Aufgabe neu verteilen',338:'Volltext inkl. OCR',351:'Neue Vorlage',359:'Auswertungsmonat',366:'Regelname',373:'Workflow-Zentrale',403:'Akte eindeutig erkannt',434:'Testzahlungen aus den letzten',457:'Wo findet das Projekt statt?',528:'Ihr Projekt.',570:'Startseite'}.items():message(i,s)
for i,k in {227:'g90-dark',240:'gw-erp-compact'}.items():
 record(i,(k in rows[i]['after']['cls'])!=(k in rows[i]['before']['cls']),'Anzeigemodus wechselt · '+k)
for i,name in {244:'due',246:'red',248:'all'}.items():
 d=call(i,'gw_erp_case_worklist')
 record(i,d.get('p_filter')==name and d.get('p_scope')=='inquiries' and d.get('p_page')==1,'Anfragen ab Seite 1 mit Filter '+name,rpc)
for i,(url,key) in {219:('gw_work27','overview'),229:('gw-v2','team'),245:('gw_owner_cockpit_overview',''),247:('gw_finance100','list'),253:('gw_vault430','list'),264:('gw_team_26','overview'),265:('gw_auto350','read'),274:('gw_ops390','home'),306:('gw_vault430','list'),307:('gw_auto350','read'),311:('gw_team_26','overview'),318:('gw_tender55','overview'),323:('gw_ops390','home'),324:('gw-v2','operations'),326:('gw_network580','firms'),327:('gw_ops390','home'),342:('gw_hub480','read'),380:('gw_growth640','board'),401:('gw_control620','finance'),558:('gw_hub480','mine')}.items():
 ok=op(i,url,key) if key else any(c['url']==url for c in rows[i]['calls'])
 if i==229:ok=ok and call(i,url,key)['data']['op']=='my_tasks'
 record(i,ok,'Zielaufruf '+url+' '+key,rpc)
for i in [282,310]:
 record(i,call(i,'gw-zoho480').get('start')==1 and 'nicht bestätigt' in text(i),'Fehlende Zoho-Antwort gemeldet. Kein Postfach angebunden.',fallback)
for i,k in {313:'held',320:'expiry'}.items():record(i,fields(i).get('filter')==k,'Verzeichnisfilter '+k)
for i,k in {267:'chooseDay',271:'selectFirm'}.items():record(i,fields(i)[k] in rows[i]['item'],'Ausgewählter Datensatz stimmt mit '+k+' überein.')
for i,name in {132:'mail',182:'tender',285:'mail',349:'finance'}.items():
 record(i,dlg(i,'desk220') and call(i,'gw_desk220','read')['p']['section']==name,'Richtiges Postfach- oder Prüfmodul · '+name,rpc)
for i,(ext,header) in {287:('.xlsx','504b'),308:('.x83','3c'),395:('.pdf','25504446'),448:('.csv','4944')}.items():
 event=rows[i]['signals'];name,size,magic,_=event[event.index('download')+1]
 record(i,name.endswith(ext) and size>30 and magic.startswith(header),'Download und Dateikennung '+ext)
for i in [280,329,301,364,365,402,550]:
 delta=change(i);more=i in [280,329]
 record(i,(delta>0 if more else delta<0),'Feldzahl nach Änderung '+str(delta))
for i,k in {370:'code',371:'rule'}.items():
 v=call(i,'gw_growth640','log')['p'][k]
 record(i,v and v in rows[i]['item'],'Verlaufsabfrage übernimmt die ausgewählte ID · '+k,rpc)
for i,(api,key,s) in {314:('network580','cancel','Storniert'),377:('growth640','pause','Regel pausiert'),441:('money280','payable','Ausgleich simuliert'),444:('money280','read','Aktualisiert'),447:('money280','reverse','Kosten storniert'),608:('ops390','alias','gebündelt'),658:('ops390','archive','Gespeichert'),668:('marketing_board','','Variante als Entwurf gespeichert')}.items():
 submitted=op(i,'gw_'+api,key) if key else any(c['url']=='gw_marketing_board' and '"p_state":' in c.get('data','') and c.get('status')==200 for c in rows[i]['calls'])
 record(i,submitted and s in text(i),'Aufruf und Rückmeldung „'+s+'“')
for i,what in {463:'gw-work-step-',513:'gw-process-phase-detail',516:'gw-work-step-request',517:'overview'}.items():
 record(i,any(what in s for s in rows[i]['scrolls']),'Sprung zum Ziel '+what)
for i in [266,432]:
 job=next(c['data'] for c in rows[i]['calls'] if c['url']=='gw-v2' and '"case"' in c.get('data',''))
 ident=json.loads(job)['data']['payload']['job_id']
 record(i,ident in rows[i]['item'] or ident=='11111111-1111-4111-8111-111111111111','Auftragsnummer in der Aktenabfrage',rpc)
record(236,change(236)<0 and op(236,'gw_erp_case_worklist'),'Manuelle Erfassung verlassen und Liste neu angefordert',rpc)
record(238,'popup' in rows[238]['signals'],'Druckfenster geöffnet')
record(241,'board140' not in rows[241]['after']['ids'] and 'Anmelden' in text(241) and any(c['url']=='logout' for c in rows[241]['calls']),'Abmeldung, Inhaberansicht entfernt')
day=next(f for f in rows[261]['item'].split('"') if len(f)==10 and '-' in f)
record(261,'.'.join(reversed(day.split('-'))) in text(261),'Zum gewählten Kalendertag gewechselt')
record(281,call(281,'gw_erp_management_read').get('p_kind')=='campaign','Kampagnenübersicht angefordert',rpc)
record(294,call(294,'gw_desk220')['p']['query']=='AU-1','Postsuche mit Auftragsnummer AU-1',rpc)
record(304,'Kundenanfrage' in text(304) and 'GW-01' in text(304) and rows[304]['scrolls'],'Sprung zur Anfrage mit Beleg GW-01')
record(355,not dlg(355,'studio600') and 'board140' in rows[355]['after']['ids'],'Dialog geschlossen, Cockpit sichtbar')
record(394,fields(394)['title']=='Probe.pdf' and op(394,'gw_studio600','read'),'Richtiges PDF im Editor')
record(414,call(414,'gw_studio600','read')['p']['rev']=='1','Erste Dokumentversion geladen',rpc)
record(515,'gw-action-toast' not in rows[515]['after']['ids'] and 'gw-action-toast' in rows[515]['before']['ids'],'Meldung geschlossen')
record(623,op(623,'gw_vault430','check') and 'nicht bestätigt' in text(623),'Upload ohne Backend-Bestätigung als unbestätigt gemeldet',fallback)
# These IDs also require successful execution of the dedicated tests in run660.py.
for group,values in {
 'positive660':[*range(500,513),*range(595,603)],
 'links660':[555,557,562,563,564,565,309,628,638],
 'list660':[223,231,232,233,234,239],
 'routes660':[224,243,258,458,459,620],
 'finance660':[128,343,422,540],
 'write660':[617,618,619,640],
 'desk220':[611]}.items():
 for i in values:
  record(i,(folder.parent/'passes'/group).read_text().strip()=='PASS','Separates Szenario · '+group,scenario)
# Verify visible results in addition to the upstream request.
for i,excerpt in {
 274:'Mitarbeiter einrichten',285:'Anfrage AN-1',294:'Anfrage AN-1',
 326:'Keine Treffer. Filter ändern',327:'Mitarbeiter einrichten',
 370:'Anfrage zur Renovierung',371:'Zweiter Versuch',
 380:'Monatsplan speichern',401:'GW-123',414:'Probe.pdf · Entwurf'
}.items():
 assert checks[i][0]==rpc and excerpt in text(i),i
 if i==414:assert 'Elektroarbeiten' in fields(i)['body']
 if i in (370,371):assert 'Protokoll ·' in text(i)
 checks[i]=[state,checks[i][1]+' · '+excerpt]
for group,items in {
 'write660':{39:'Anfrage mit Region Bonn',77:'Angebot über 23.020 Cent mit Fachbetriebs-ID',104:'Abschlussprüfung mit Revision',109:'Gesprächsergebnis mit Fachbetriebs-ID',127:'Nachweis mit Auftrag und Notiz'},
 'overview660':{264:'Mitarbeiterübersicht',311:'Mitarbeiterübersicht',318:'Ausschreibungsübersicht'},
 'retry660':{132:'Posteingang',182:'Vergabeprüfung',349:'Zahlungsabgleich',265:'Workflow-Zentrale',307:'Workflow-Zentrale'},
 'inbox660':{299:'X84 einlesen',305:'Positionen validieren',558:'Persönlichen Hinweis ohne Inhabermenü anzeigen'}
}.items():
 assert (folder.parent/'passes'/group).read_text().strip()=='PASS'
 for i,detail in items.items():
  assert checks[i][0] in (rpc,guard)
  label=' · Nach Ausfall neu geladen' if group in ('retry660','overview660') else ''
  checks[i]=[scenario,checks[i][1]+' · '+detail+label]
print('Unmatched',sorted(ids-checks.keys()))
print(Counter(v[0] for v in checks.values()))
assert set(checks)==ids
if len(sys.argv)>2:
 with Path(sys.argv[2]).open('x',encoding='utf-8-sig',newline='') as out:
  writer=csv.writer(out,delimiter=';')
  writer.writerow(['ID aus R650','Art','Bereich','Prüfprogramm','Merkmal','Prüfstatus','Beleg','Grenze des Nachweises'])
  modules={'auto350':'Workflows','board140':'Unternehmenscockpit','close170':'Auftragsabschluss','control620':'Finanzen und Post','desk220':'Postfach und Prüfungen','entry140':'Navigation','flow161':'Ausschreibung','growth640':'Vertrieb und Regeln','guide560':'Prozessleitfaden','hub480':'Vertriebszentrale','intake530':'Anfrageformular','master190':'Stammdaten','money280':'Finanzverwaltung','network580':'Personal und Betriebe','ops390':'Prüfzentrale','orders540':'Aufträge','studio600':'Dokumente und Vergabe','vault430':'Belegarchiv','work110':'Aufgaben'}
  for i in sorted(ids):
   f,key,suite=targets[i]
   kind,what=checks[i]
   if key.startswith(('=','+','-','@')):key="'"+key
   limit={state:'Geprüft im lokalen Testzustand.',guard:'Gültigen Vorgang getrennt prüfen.',rpc:'Zielaufruf belegt. Antwort und Ergebnis offen.',scenario:'Lokale Testdaten und simulierte Dienste.',fallback:'Erfolgsfall des externen Dienstes offen.'}[kind]
   if i in (264,311,318):limit='Zielmodul mit unvollständiger und danach gültiger Testantwort geprüft.'
   if i in (229,253,281,306,323,342):limit='Testantwort für die Zielansicht unvollständig. Mit passender Antwort wiederholen.'
   if i in (617,618,619,39,77,104,109,127):limit='Übermittelte Daten geprüft. Speicherung simuliert.'
   if i==640:limit='Fehlende Bestätigung und abgewiesener Entwurf geprüft.'
   if i==627:limit='Leere Positionsliste abgewiesen. Mit Positionen unter ID 628 geprüft.'
   if i==626:limit='Veröffentlichung ohne passende Bietervorschau blockiert.'
   writer.writerow([i,'Formular' if f else 'Bedienelement',modules[suite],suite,key,kind,what,limit])
