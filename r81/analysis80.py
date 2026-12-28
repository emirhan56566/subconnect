"""Local processing. No document text leaves this process."""
import json,re,subprocess,tempfile,io,os
from pathlib import Path
from functools import lru_cache
from decimal import Decimal
from lxml import etree as ET

BASE=Path(__file__).parent
trades=json.loads((BASE/'trades.json').read_text())
@lru_cache(maxsize=1)
def model():
    from sklearn.feature_extraction.text import TfidfVectorizer
    from sklearn.linear_model import LogisticRegression
    from sklearn.pipeline import make_pipeline
    samples=[]; labels=[]
    for trade,hints in trades.items():
        for term in [trade,*hints.split(', ')]:
            samples.extend([term,trade+' '+term]); labels.extend([trade,trade])
    return make_pipeline(TfidfVectorizer(analyzer='char_wb',ngram_range=(3,5),sublinear_tf=True),
                         LogisticRegression(C=8,random_state=0,max_iter=400)).fit(samples,labels)

def analyse(text):
    if not text.strip(): raise ValueError('Kein Text erkannt. Kontrast und Sprache prüfen.')
    if len(text)>120000: raise ValueError('Dokument aufteilen')
    net=model()
    lines=[x.strip() for x in text.splitlines() if x.strip()]
    quantities=re.compile(r'(?<![\d.,])(\d+(?:[.,]\d+)?)\s*(m[²³23]|Stück|Stk|lfm|m|kg|h|t)\b',re.I)
    scored=net.predict_proba([text])[0]
    best=[{'Gewerk':str(net.classes_[i]),'Modellwert':round(float(scored[i]),3)} for i in scored.argsort()[::-1][:3]]
    rows=[]
    for n,line in enumerate(lines,1):
        for m in quantities.finditer(line):
            rows.append(dict(name=line[:200],qty=m[1].replace(',','.'),unit=m[2].replace('2','²').replace('3','³'),line=n))
            if len(rows)>100:raise ValueError('Mehr als 100 Mengen. Dokument aufteilen.')
    openq=['Ausführungsort und Zeitraum bestätigen','Material, Nebenleistungen und Entsorgung abgrenzen']
    if not rows:openq.append('Mengen und Einheiten nachfordern')
    if best[0]['Modellwert']<0.24: openq.append('Gewerk unklar. Manuell zuordnen.')
    return {'Vorschläge':best,'Positionen':rows,'Rückfragen':openq,
            'Planangaben':[x[:220] for x in lines if re.search(r'\b(Grundriss|Schnitt|Maßstab|Massstab|Ebene|Planstand|Revision|[OE]G|Raum)\b|\b1\s*:\s*\d+',x,re.I)][:50],
            'Textauszug':text[:2500],'Hinweis':'Prüfentwurf. Modellwerte sind keine kalibrierten Wahrscheinlichkeiten. Keine geometrische Vermessung.'}

def proc(args,limit=35):
    r=subprocess.run(args,capture_output=True,timeout=limit)
    if r.returncode:raise ValueError('Datei unlesbar oder Werkzeug nicht verfügbar')
    return r.stdout.decode('utf8','replace')
def read_document(raw):
    with tempfile.TemporaryDirectory() as tmp:
        path=Path(tmp)/'input';path.write_bytes(raw)
        def ocr(pic):
            lang='deu' if 'deu' in proc(['tesseract','--list-langs']).split() else 'eng'
            return '[OCR '+lang+']\n'+proc(['tesseract',str(pic),'stdout','-l',lang,'--psm','6'])
        if raw.startswith(b'%PDF-'):
            count=int(re.search(r'Pages:\s*(\d+)',proc(['pdfinfo',str(path)]))[1])
            if not 1<=count<=12: raise ValueError('PDF auf höchstens 12 Seiten aufteilen')
            pages=[]
            for n in range(1,count+1):
                args=['-f',str(n),'-l',str(n)]
                text=proc(['pdftotext',*args,'-layout',str(path),'-'])
                if len(text.strip())<22:
                    proc(['pdftoppm',*args,'-singlefile','-scale-to','2300','-png',str(path),tmp+'/pic'])
                    text=ocr(tmp+'/pic.png')
                pages.append('[Seite '+str(n)+']\n'+text)
            return '\n'.join(pages)
        if raw.startswith((b'\x89PNG',b'\xff\xd8')):
            from PIL import Image
            with Image.open(io.BytesIO(raw)) as im:
                if im.width*im.height>14000000:raise ValueError('Bild zu groß')
                im.convert('RGB').save(tmp+'/pic.png')
            return ocr(tmp+'/pic.png')
        return raw.decode('utf-8-sig')

def gaeb(raw,prices=None):
    doc=ET.fromstring(raw,ET.XMLParser(load_dtd=False,no_network=True,resolve_entities=False,huge_tree=False))
    ns=ET.QName(doc).namespace or ''
    if doc.getroottree().docinfo.doctype or ET.QName(doc).localname!='GAEB' or not re.fullmatch(r'https?://www.gaeb.de/GAEB_DA_XML/DA8[34]/3\.[234]/?',ns):
        raise ValueError('Nur GAEB DA XML 3.2–3.4 X83/X84 ohne DTD')
    tag=lambda k:'{'+ns+'}'+k
    dp=doc.find('.//'+tag('DP'))
    if dp is None or dp.text not in ['83','84'] or '/DA'+dp.text+'/' not in ns:raise ValueError('Datenaustauschphase widersprüchlich')
    if prices is not None and dp.text!='83':raise ValueError('Nur X83 bepreisen')
    result=[]; ids=set()
    for item in doc.iter(tag('Item')):
        code=item.get('ID')
        if not code or code in ids or len(ids)>=2000:raise ValueError('Positions-ID fehlt, doppelt oder Limit erreicht')
        ids.add(code)
        path=[a.get('RNoPart','') for a in reversed(list(item.iterancestors(tag('BoQCtgy'))))]+[item.get('RNoPart','')]
        val=lambda k:(item.findtext(tag(k)) or '').strip()
        qty=val('Qty'); unit=val('QU')
        if qty and not re.fullmatch(r'\d{1,9}(\.\d{1,6})?',qty):raise ValueError('Menge prüfen')
        if dp.text=='83' and (not qty or not unit or Decimal(qty)<=0):raise ValueError('Menge oder Einheit fehlt')
        desc=item.find('.//'+tag('OutlineText'))
        if desc is None:desc=item.find('.//'+tag('Description'))
        name=' '.join(desc.itertext()).strip() if desc is not None else ''
        if prices is not None:
            price=str(prices.get(code,'')).replace(',','.')
            if not re.fullmatch(r'\d{1,8}(\.\d{1,2})?',price) or val('UP'):raise ValueError('Jede ID genau einmal in EUR bepreisen')
            ET.SubElement(item,tag('UP')).text=price
            from decimal import ROUND_HALF_UP
            ET.SubElement(item,tag('IT')).text=str((Decimal(qty)*Decimal(price)).quantize(Decimal('.01'),rounding=ROUND_HALF_UP))
        result.append(dict(id=code,oz='.'.join(filter(bool,path)),name=name[:500],qty=qty,unit=unit,preis=val('UP'),gesamt=val('IT')))
    if not ids:raise ValueError('Keine Positionen')
    if prices is None:return result
    if set(prices)!=ids:raise ValueError('Preis-IDs stimmen nicht überein')
    dp.text='84'
    return ET.tostring(doc,encoding='UTF-8',xml_declaration=True).replace(ns.encode(),ns.replace('/DA83/','/DA84/').encode())
