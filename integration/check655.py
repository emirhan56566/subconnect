"""Verify probe coverage. Run the outcome and permission tests separately."""
import sys,json
from pathlib import Path
assert __debug__
base=Path(sys.argv[1])
targets=json.loads(Path('integration/targets655.json').read_text())
buttons={i for i,f,*_ in targets if not f}
forms={i for i,f,*_ in targets if f}
assert (len(targets),len(buttons),len(forms))==(351,325,26)
def collect(folder):
 result={}
 for p in (base/folder).glob('*.json'):
  for k,v in json.loads(p.read_text()).items():
   assert int(k) not in result,k
   assert 'pageerror' not in v.get('signals',[]),k
   result[int(k)]=v
 return result
first=collect('probes')
second=collect('filled')
assert first.keys()==buttons|forms,sorted((buttons|forms)^first.keys())
disabled={i for i,v in first.items() if v.get('disabled')}
links={i for i,v in first.items() if v.get('link')}
assert disabled=={124,170,235},disabled
assert links=={89,146} and first[89]['link']=='https:' and first[146]['link']=='data:'
for i in buttons-disabled-links:
 assert first[i].get('toggle') or 'click' in first[i]['events'],i
for i in forms:
 assert first[i]['expected']==next(key for n,_,key,_ in targets if n==i)
 assert set(first[i]['events'])&{'submit','invalid'},i
 if 'invalid' in first[i]['events']:assert not first[i]['calls'],i
assert second.keys()=={608,611,617,619,623,624,626,627,628,638,640,658,660,668}
for i,v in second.items():
 assert 'submit' in v['events'] and v['expected']==first[i]['expected'],i
print('PASS 325 control signatures, 26 form signatures, 14 additional filled submissions')
