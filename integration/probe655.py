"""One disposable browser scenario per action. Run in separate processes per suite."""
import json,sys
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
probe=Path('integration/probe655.js').read_text().replace('/* signatures */',signatures)
if '--filled' in sys.argv:
 # Repeat the negative cases that have no separate outcome test.
 targets=[t for t in targets if t[0] in {608,611,617,619,623,624,626,627,628,638,640,658,660,668}]
 assert targets
 probe=probe.replace('const before=state()',Path('integration/fill655.js').read_text()+'\n  const before=state()')
read=Path.read_text
def short(self,*a,**kw):
 s=read(self,*a,**kw)
 if self.name=='entry140.test.py':
  s=s[:s.index('for path in (')]+s[s.index("p.goto('http://localhost/r430-online.html')"):]
 return s
Path.read_text=short
source=Path('integration/'+suite+'.test.py')
scenario=source.read_text()
if '--filled' in sys.argv and suite=='flow161':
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
 for name in ('dialog','download','pageerror','popup'):
  def record(e,event=name):
   signals.append(event)
   if event=='pageerror':print('page error',str(e)[:150],flush=True)
  if name=='dialog':
   # Do not replace the original suite's dialog handler.
   continue
  current.on(name,record)
 return current
Browser.new_page=page
def remaining():
 return [t for t in targets if str(t[0]) not in result or result[str(t[0])].get('disabled')]
def save():
 out.write_text(json.dumps(result,ensure_ascii=False,indent=1))
def observe():
 global busy
 if busy or current is None or current.is_closed() or current.url=='about:blank':return
 busy=True
 try:
  signals.clear()
  rep=evaluate(current,probe,remaining())
  for i in rep['disabled']:result.setdefault(str(i),{'disabled':True})
  for i in rep['toggled']:result[str(i)]={'toggle':True}
  for i,protocol in rep['links']:result[str(i)]={'link':protocol}
  if 'action' in rep:
   action=rep['action']
   action['signals']=signals[:]
   result[str(action['id'])]=action
   if 'submit' in action['events'] or 'invalid' in action['events']:
    for i,f,key,_ in remaining():
     if f and key==action['expected']:result[str(i)]=dict(action,via=action['id'])
   print(suite,len(result),'/',len(targets),action,flush=True)
   save()
   raise Restart
  if any(rep.values()):save()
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
print('remaining',remaining())
