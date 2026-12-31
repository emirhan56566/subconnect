"""Reproduce the R660 local browser checks using a fresh temporary directory."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess,json,sys
assert __debug__
def run(script,*args):
 subprocess.run([sys.executable,'integration/'+script+'.py',*args],check=True)
with TemporaryDirectory(prefix='gw-qa-') as tmp:
 root=Path(tmp)
 (root/'passes').mkdir()
 ids=set(json.loads(Path('integration/open660.json').read_text()))
 suites={suite for i,_,_,suite in json.loads(Path('integration/targets655.json').read_text()) if i in ids}
 for suite in sorted(suites):run('trace660',suite,root/'results')
 for suite in ('positive660','links660','write660','routes660','finance660','list660','desk220','retry660','inbox660','overview660'):
  run(suite+'.test')
  (root/'passes'/suite).write_text('PASS')
 run('check660',root/'results',*sys.argv[1:])
