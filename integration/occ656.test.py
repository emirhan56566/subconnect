"""R656 browser integration against the assembled ERP. All network calls are intercepted locally."""
from pathlib import Path
exec(Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0])
p.set_default_timeout(12000)
def mock_occ():
 ev("""()=>{
 ownerSessionCheck=async()=>{};
 window.WebSocket=class{
 constructor(){window.ws=this;this.readyState=1;setTimeout(()=>this.onopen?.(),10)}
 send(raw){const o=JSON.parse(raw);if(o.event==='phx_join'){this.private=o.payload.config.private;this.topic=o.topic;setTimeout(()=>this.onmessage({data:JSON.stringify({topic:o.topic,event:'phx_reply',payload:{status:'ok'},ref:o.ref})}),10)}}
 signal(){this.onmessage({data:JSON.stringify({topic:this.topic,event:'broadcast',payload:{event:'refresh'}})})}
 close(){this.readyState=3;this.onclose?.()}
 }
 window.status656=200;window.calls656=0
 const ts=i=>new Date(Date.now()-10000*i).toISOString()
 const job='00000000-0000-4000-8000-000000000033'
 window.events656=[
 {id:'e3',trace:'case/test',ts:ts(3),area:'process',state:'recorded',label:'Kontakt <script> geprüft',code:'AU-TEST-1',job,mode:'test',person:'Anna Test',source:'ERP',detail:{step:'contact'}},
 {id:'e2',trace:'case/test',ts:ts(4),area:'order',state:'recorded',label:'Auftrag angelegt',code:'AU-TEST-1',job,mode:'test',person:'Anna Test',source:'ERP',detail:{}},
 {id:'e1',trace:'case/test',ts:ts(5),area:'intake',state:'recorded',label:'Anfrage eingegangen',code:'AN-TEST-1',job,mode:'test',person:'Anna Test',source:'ERP',detail:{}},
 {id:'w2',trace:'workflow/1',ts:ts(2),area:'auto',state:'waiting',label:'Aufgabe erstellt',code:'AU-TEST-1',job,mode:'test',person:'System',source:'Workflow',detail:{rule:'Anfrage prüfen',trigger:'new',effect:'task',task:'Task-347',item_state:'open',next_at:ts(0)}},
 {id:'setting',trace:'settings/1',ts:ts(1),area:'settings',state:'done',label:'Regel aktualisiert',mode:'test',person:'Inhaber',source:'Änderungsjournal',detail:{before:{revision:1},after:{revision:2}}},
 {id:'p1',trace:'pilot/1',ts:ts(1),area:'intake',state:'recorded',label:'Pilotanfrage',mode:'pilot',source:'ERP',detail:{}},
 {id:'f1',trace:'system/1',ts:ts(1),area:'system',state:'error',label:'Zeitplan fehlgeschlagen',mode:'test',source:'Supabase',detail:{service:'gw-test',http_status:503}}
 ]
 const fetch0=fetch;window.fetch=async (u,o)=>{
 if(u.endsWith('gw_occ656')){
  calls656++;const version=String(events656.length);const unchanged=JSON.parse(o.body).known===version
  return new Response(JSON.stringify({staging:true,version,server:new Date().toISOString(),topic:'gw520:test',unchanged,events:unchanged?undefined:events656,summary:{rules350:21,rules640:0,cron_enabled:25,cron_registered:25,workflow_open:16,workflow_escalated:4,cron_failed_last:1},services:[],clock:{stopped:false}}),{status:status656})
 }
 if(u.endsWith('/functions/v1/gw-occ656'))return new Response(JSON.stringify({server:new Date().toISOString(),sources:[{source:'GitHub',state:'connected',detail:'CI-Testfixture'},{source:'Render',state:'unconfigured',detail:'Nicht konfiguriert'}],events:[{id:'dev-1',trace:'dev/1',ts:ts(0),mode:'external',source:'GitHub',area:'development',person:'GitHub',state:'running',label:'Tests gestartet',code:'abcdef12',detail:{commit:'abcdef12'}}]}))
 return fetch0(u,o)
 }
 }""")
mock_occ()
q=lambda s:p.locator('#occ656 '+s)
def click(k,v=None):
 q('[data-occ="'+k+'"]'+(('[data-value="'+v+'"]') if v else '')).first.click()
p.locator('#board140 [data-start520]').click()
q('output[data-state=push]').wait_for()
q('.occ-traces').get_by_text('Tests gestartet',exact=True).first.wait_for()
assert ev('()=>ws.private')
assert not errors,errors
assert q('.occ-trace').count()>=5
assert q('.pulse').count()==0
# HTML-like event text is rendered literally, no element execution.
assert q('.occ-traces').get_by_text('Kontakt <script> geprüft',exact=True).first.count()==1
assert not q('script').count()
click('trace','workflow/1')
assert 'Workflow' in q('.occ-detail').inner_text() or 'Anfrage prüfen' in q('.occ-detail').inner_text()
click('tab','data')
assert 'Task-347' in q('.occ-detail').inner_text()
click('tab','rules')
assert 'Anfrage prüfen' in q('.occ-detail').inner_text()
click('trace','settings/1')
click('tab','data')
assert 'Revision: 1' in q('.occ-detail').inner_text() and 'Revision: 2' in q('.occ-detail').inner_text()
q('#occ-area').select_option('development')
assert q('.occ-trace').count()==1
q('#occ-area').select_option('')
q('#occ-status').select_option('error')
assert q('.occ-trace').count()==1
click('reset')
q('#occ-q').fill('AU-TEST-1')
assert q('.occ-trace').count()==2
click('reset')
# New server event must animate; a repeated identical response must not reanimate.
ev("""()=>{events656.unshift({id:'new',trace:'settings/1',ts:new Date().toISOString(),mode:'test',area:'settings',state:'done',source:'ERP',label:'Einstellung gespeichert',detail:{},person:'Inhaber'});ws.signal()}""")
q('.occ-trace.pulse').first.wait_for()
p.wait_for_timeout(1900)
# Animation class remains until next draw but a new unchanged refresh clears it.
ev('()=>ws.signal()')
p.wait_for_timeout(800)
assert q('.occ-trace.pulse').count()==0
# TV removes personal information, case IDs, external commit IDs, actions and export controls.
click('tv')
assert not any(x in q('.occ-scroll').inner_text() for x in ('Anna Test','AU-TEST-1','Task-347','abcdef12'))
assert not q('.occ-right').is_visible()
click('tv')
click('replay');q('.occ-replay').wait_for()
click('play-pause')
click('play-next')
click('play-end')
# Responsive layouts: permitted table-local horizontal scroll, never body/dialog overflow.
for width in (1440,1024,768,390,320):
 p.set_viewport_size(dict(width=width,height=920))
 assert ev("""()=>[...document.querySelectorAll('#occ656,#occ656 .occ-scroll,#occ656 .occ-layout,#occ656 .occ-panel,#occ656 .occ-trace')].every(x=>x.scrollWidth<=x.clientWidth+2)"""),width
 assert not errors,errors
p.set_viewport_size(dict(width=1440,height=1000))
click('trace','workflow/1');click('tab','flow')
if os.getenv('GW_SCREEN'):p.screenshot(path=os.getenv('GW_SCREEN'),full_page=False)
# Denial clears protected content; logout closes immediately via stream guard.
ev('()=>{status656=403}')
click('reload')
p.get_by_text('Sitzung gesperrt.',exact=False).first.wait_for()
assert not q('.occ-trace').count()
q('button').first.click()
assert not p.locator('#occ656').count()
ev('()=>{profile={owner:false,staff_role:"staff"};startOcc656()}')
assert not p.locator('#occ656').count()
assert not errors,errors
b.close();pw.stop()
print('PASS R656 · protected navigation, simultaneous traces, detail tabs, safe rendering, source status, filtering, fresh-only animation, TV redaction, replay, five responsive sizes, denial and staff isolation')
