"""Regression for a close button covering the invoice chain on narrow screens."""
from pathlib import Path
assert __debug__
exec(Path('integration/fixture655.py').read_text())
fixture('orders540',"p.locator('#board140 [data-order540]').click()")
try:
 p.set_default_timeout(6000)
 src=Path('integration/ops390.test.py').read_text()
 end=src.index('await f100Show(invoice400Test)')
 setup=src[src.rindex('ev("""async()=>{',0,end):src.index('""")',end)+4]
 exec(setup)
 chain=p.locator('#finance100').get_by_text('Belegkette & QR-Code',exact=True)
 close=p.locator('#finance100 [data-f100=close]').first
 for w,h in [(320,640),(390,844),(740,360),(768,1024),(1366,920)]:
  p.set_viewport_size(dict(width=w,height=h))
  chain.evaluate("el=>el.scrollIntoView({block:'start',behavior:'instant'})")
  chain.click(trial=True)
  assert chain.evaluate("""el=>{
   const a=el.getBoundingClientRect(),b=document.querySelector('#finance100 [data-f100=close]').getBoundingClientRect()
   return a.top>=b.bottom||a.bottom<=b.top||a.left>=b.right||a.right<=b.left
  }"""),(w,h)
  close.click(trial=True)
 assert not errors,errors
 print('PASS R670 · Belegkette und Schließen in fünf Ansichten erreichbar')
finally:
 b.close();pw.stop()
