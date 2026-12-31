"""One disposable browser scenario per action. Run in separate processes per suite."""
import json,sys,hashlib
from pathlib import Path
from playwright.sync_api import Browser,Page,Locator
assert __debug__
suite,folder=sys.argv[1:3]
targets=[r for r in json.loads(Path('integration/targets655.json').read_text()) if r[3]==suite]
assert targets and suite.isalnum()
out=Path(folder)/(suite+'.json')
out.parent.mkdir(exist_ok=True,parents=True)
result=json.loads(out.read_text()) if out.exists() else {}
signatures=Path('integration/inspect650.py').read_text().split('init=r"""(()=>{')[1].split('function emit')[0]
probe=Path('integration/trace660.js').read_text().replace('/* signatures */',signatures)
pending=set(json.loads(Path('integration/open660.json').read_text()))
targets=[t for t in targets if t[0] in pending]
assert targets
probe=probe.replace('/* fill */',Path('integration/fill655.js').read_text())
read=Path.read_text
def short(self,*a,**kw):
 s=read(self,*a,**kw)
 if self.name=='entry140.test.py':
  s=s[:s.index('for path in (')]+s[s.index("p.goto('http://localhost/r430-online.html')"):]
 return s
Path.read_text=short
source=Path('integration/'+suite+'.test.py')
scenario=source.read_text()
if suite=='flow161':
 # The default publishing scenario intentionally has no available job.
 assert scenario.count('const data={jobs:[],')==1
 scenario=scenario.replace('const data={jobs:[],',"const data={jobs:[{id:'local-655',title:'Muster',region:'Koblenz'}],")
code=compile(scenario,str(source),'exec')
new=Browser.new_page
evaluate=Page.evaluate
class Restart(BaseException):pass
def page(self,*a,**kw):
 global current
 current=new(self,*a,**kw)
 for name in ('download','pageerror','popup'):
  def record(e,event=name):
   signals.append(event)
   if event=='download':
    raw=e.path().read_bytes()
    signals.append([e.suggested_filename,len(raw),raw[:12].hex(),hashlib.sha256(raw).hexdigest()])
   if event=='pageerror':print('page error',str(e)[:150],flush=True)
  current.on(name,record)
 return current
Browser.new_page=page
def remaining():
 return [t for t in targets if str(t[0]) not in result]
def save():
 out.write_text(json.dumps(result,ensure_ascii=False,indent=1))
def observe():
 global busy
 if busy or current is None or current.is_closed() or current.url=='about:blank':return
 busy=True
 try:
  signals.clear()
  rep=evaluate(current,probe,remaining())
  if 'action' in rep:
   action=rep['action']
   action['signals']=signals[:]
   result[str(action['id'])]=action
   print(suite,len(result),'/',len(targets),action['id'],flush=True)
   save()
   raise Restart
 finally:busy=False
def wrap(cls,method):
 fn=getattr(cls,method)
 def call(self,*args,**kw):
  observe()
  return fn(self,*args,**kw)
 setattr(cls,method,call)
for name in ['click','fill','check','select_option','hover','press','evaluate','set_input_files','wait_for','inner_text','count','is_visible']:
 wrap(Locator,name)
for name in ['click','evaluate','wait_for_function','set_viewport_size','goto','close']:
 wrap(Page,name)
wrap(Browser,'close')
while remaining():
 current=None
 busy=False
 signals=[]
 env={'__name__':'__main__','__file__':str(source)}
 try:
  exec(code,env)
  break
 except Restart:pass
 finally:
  busy=True
  for k,fn in [('db','terminate'),('db','wait'),('b','close'),('pw','stop')]:
   try:getattr(env[k],fn)()
   except Exception:pass
assert not remaining(),remaining()
