from pathlib import Path
import tempfile,json
from acceptance import run
with tempfile.TemporaryDirectory() as root:
    states=run(root,True)
for s in states.values():
    s['events']={}
    for v in s['docs'].values():
        v.pop('checksum');v.pop('group')
    for t in ['members','mail','drafts','docs','pipeline']:
        s[t]={str(i+1):v for i,v in enumerate(s[t].values())}
    s['profile']={}
src=Path('tour.template').read_text()
Path('Gewerkora-R81-Rollenvergleich.html').write_text(src.replace('ROLE_DATA',json.dumps(states,ensure_ascii=False).replace('<','\\u003c')))
