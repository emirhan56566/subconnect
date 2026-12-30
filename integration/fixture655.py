"""Shared Playwright setup, using existing offline scenarios."""
def fixture(name,end):
 src=Path('integration/'+name+'.test.py').read_text()
 assert src.count(end)==1,(name,end)
 prefix=src.split(end)[0]
 # The entry suite covers all alias routes. Only repeat the owner setup here.
 marker="Path('integration/entry140.test.py').read_text()"
 if name!='entry140' and marker in prefix:
  template=Path('integration/entry140.test.py').read_text()
  globals()['entry655']=template[:template.index('for path in (')]+template[template.index("p.goto('http://localhost/r430-online.html')"):]
  prefix=prefix.replace(marker,'entry655')
 exec(prefix,globals())
