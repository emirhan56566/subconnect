"""Reproduce the 45 focused follow-ups. Only export after every assertion passed."""
import csv,json,sys,subprocess,re
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
if not __debug__:raise SystemExit('Assertions required')
def load(name):return json.loads(Path('integration/'+name+'.json').read_text())
targets={i:(form,label) for i,form,label,_ in load('targets655')}
matrix=load('open670')
ids={i for i,*_ in matrix}
assert len(matrix)==len(ids)==45 and ids<=set(load('open660'))
modes={
 'navigation670':'Navigation mit simulierten Antworten, teils direkter Aufruf der Zielansicht',
 'case670':'Aktenansicht mit simulierten Antworten',
 'hub670':'Postfach, Speicher und externe Dienste simuliert',
 'operations670':'Lokales PostgreSQL, gespeicherte Daten erneut gelesen',
 'links670':'Lokale Datenbank mit simulierten Übergaben und Vorlagendaten',
 'studio670':'Lokales PostgreSQL, Portal und Bieter simuliert',
 'tender670':'Testportal im Browser simuliert'
}
def run(name):
 script='integration/'+name+'.test.py'
 result=subprocess.run([sys.executable,script],check=True,stdout=subprocess.PIPE,text=True)
 passed=[int(s) for line in result.stdout.splitlines() if re.fullmatch(r'PASS( [0-9]+)+',line) for s in line.split()[1:]]
 expected=sorted(i for i,_,_,suite,_ in matrix if suite==name)
 assert sorted(passed)==expected and expected,(name,passed,expected)
 print(name,len(passed),flush=True)
assert {s for _,_,_,s,_ in matrix}==modes.keys()
with ThreadPoolExecutor(max_workers=2) as pool:list(pool.map(run,modes))
if len(sys.argv)>1:
 with open(sys.argv[1],'w',encoding='utf-8-sig',newline='') as f:
  writer=csv.writer(f,delimiter=';')
  writer.writerow(['ID aus R650','Art','Bereich','Merkmal','Nachweis R660','R670 lokal','Geprüftes Ergebnis','Prüfumgebung und Grenzen','Testprogramm'])
  for i,area,prev,suite,description in matrix:
   form,label=targets[i]
   writer.writerow([i,'Formular' if form else 'Bedienelement',area,label,prev,'Bestanden',description,modes[suite],suite+'.test.py'])
print('PASS R670 · 45/45 lokal')
