"""Offline R520. Uses R140 login fixture, isolated transport and fictional cases."""
from pathlib import Path
exec(Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0])
p.set_default_timeout(5000)
def mock():
 ev("""()=>{
 ownerSessionCheck=async()=>{}
 window.WebSocket=class {
  constructor(url){window.ws=this; this.readyState=1;setTimeout(()=>this.onopen?.(),10)}
  send(raw){
   const o=JSON.parse(raw)
   if(o.event==='phx_join'){this.private=o.payload.config.private;this.topic=o.topic
    setTimeout(()=>this.onmessage({data:JSON.stringify({topic:o.topic,event:'phx_reply',payload:{status:'ok'},ref:o.ref})}),10)}
  }
  signal(){this.onmessage({data:JSON.stringify({topic:this.topic,event:'broadcast',payload:{event:'refresh'}})})}
  close(){this.readyState=3;this.onclose?.()}
 }
 window.status520=200;window.calls520=0
 const defaults={track:'a',job:'a',mode:'test',code:'AU-2026-001',person:'Test-Team',lat:50.4,lon:7.5}
 window.events520=[['money','pay',12345],['money','refund',-2345],['team','done'],['auto','engine_error'],['intake','pilot'],['process','confirm'],['bid','lot'],['mail','Testfehler'],['file','reviewed'],['order','order'],['intake','inquiry']].map(([area,op,cents],i)=>({...defaults,area,op,cents,id:String(i),ts:new Date(Date.now()-i*600000).toISOString(),alarm:['engine_error','Testfehler'].includes(op)}))
 Object.assign(events520[4],{job:null,track:'b',code:null,mode:'pilot',person:null,lat:52.5,lon:13.4})
 const old=fetch
 window.fetch=async (u,o)=>{
 if(!u.endsWith('gw_live520'))return old(u,o)
 calls520++
 const version=String(events520.length)
 const unchanged=JSON.parse(o.body).known===version
 return new Response(JSON.stringify({version,unchanged,staging:true,topic:'gw520:test',server:new Date().toISOString(),events:unchanged?undefined:events520,clock:{stopped:false,last:events520[0].ts}}),{status:status520})
 }
}""")
mock()
q=lambda s:p.locator('#live520 '+s)
def click(k,v=None):
 q('[data-l="'+k+'"]'+(('[data-v="'+v+'"]') if v else '')).first.click()
def ready():
 q('output[data-state=push]').wait_for()
 assert ev('()=>ws.private')
 assert not errors,errors
p.locator('#board140 [data-start520]').click()
p.locator('#occ656 [data-occ=classic]').click()
ready()
assert q('.pulse').count()==0
assert q('.stats b').all_text_contents()==['2','1','1','2']
if os.getenv('GW_SCREEN'):p.screenshot(path='helper/screen.png')
ev("""()=>{events520.unshift({...events520[9],id:'event',ts:new Date().toISOString()});ws.signal()}""")
q('.node.pulse').wait_for()
assert q('.stats b').all_text_contents()[1]=='2'
assert q('.node.pulse').count()==1
ev('()=>ws.signal()')
p.wait_for_timeout(800)
assert q('.stats b').all_text_contents()[1]=='2'
for w in (1440,1024,768,390,320):
 p.set_viewport_size(dict(width=w,height=880))
 for k in ['home','map','team','money','alarm','log']:
  click('page',k)
  assert not errors,errors
  assert ev("""()=>[...document.querySelectorAll('#live520,#live520 .scroll,#live520 main,#live520 section,#live520 button')].every(x=>x.scrollWidth<=x.clientWidth+2)"""),(k,w)
  if k=='money':assert '100,00' in q('.stats').inner_text()
  if k=='alarm':assert q('.bad').count()==2
  if k=='team':assert 'Test-Team' in q('.meter').first.inner_text()
  if k=='map':assert q('.pin').count()==2
p.set_viewport_size(dict(width=1320,height=960))
click('page','map')
q('.pin').first.click()
assert q('.entry').count()==11
click('page','log')
q('#q520').fill('Test-Team')
assert q('.entry').count()==11
click('reset')
q('#mode520').select_option('pilot')
assert q('.entry').count()==1 and q('[data-l=case]').count()==0
click('reset')
click('play')
click('pause')
assert '1 von 12' in q('.context').inner_text()
click('advance')
assert '2 von 12' in q('.context').inner_text()
click('speed')
click('end')
click('tv')
assert not any(s in q('main').inner_text() for s in ['AU-2026','Test-Team','€'])
assert not q('nav').is_visible()
click('tv')
ev('()=>ws.close()')
q('output[data-state=poll]').wait_for()
ev('()=>status520=500')
click('reload')
q('output[data-state=offline]').wait_for()
assert q('[data-l=case]').count()==0
ev('()=>status520=403')
click('reload')
p.get_by_text('Sitzung gesperrt.',exact=False).first.wait_for()
assert not q('.entry').count()
q('button').first.click()
mock()
p.locator('[data-gw-group="Meine Zentrale"] summary').click()
p.locator('[data-gw-group="Meine Zentrale"] [data-start520]').click()
p.locator('#occ656 [data-occ=classic]').click()
ready()
ev('()=>ownerClearSession()')
assert not p.locator('#live520').count()
assert ev('()=>ws.readyState===3')
assert not errors,errors
p.goto('http://localhost/r520-online.html')
confirm_owner()
p.locator('#live520').wait_for()
assert not errors,errors
b.close();pw.stop()
print('PASS R520 · owner login, live link, 30 layouts, push & fallback, data, replay, TV, revocation and cleanup')
