"""Measure controls in isolated browser suites, including cross-container hits."""
from pathlib import Path
import json,sys,runpy
from playwright.sync_api import Browser
assert __debug__
suite=Path(sys.argv[1])
assert suite.parent==Path('integration') and suite.name.endswith('.test.py')
dest=Path(sys.argv[2])
dest.mkdir(exist_ok=True,parents=True)
new=Browser.new_page
stats={}
def page(*args,**kwargs):
 p=new(*args,**kwargs)
 def receive(m):
  if not m.text.startswith('LAY670:'):return
  width,area,count,small,issues=json.loads(m.text[7:])
  z=stats.setdefault(str(width)+' '+area,dict(samples=0,controls=0,small=0,issues=[]))
  z['samples']+=1
  z['controls']=max(z['controls'],count)
  z['small']=max(z['small'],small)
  for s in issues:
   if s not in z['issues']:z['issues'].append(s)
 p.on('console',receive)
 p.add_init_script(Path('integration/layout670.js').read_text())
 return p
Browser.new_page=page
sys.argv=[str(suite)]
try:runpy.run_path(str(suite),run_name='__main__')
finally:(dest/(suite.stem+'.json')).write_text(json.dumps(stats,ensure_ascii=False))
