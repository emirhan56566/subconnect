"""Generate a human-readable view of an unposted test invoice."""
from io import BytesIO
from base64 import b64decode
from xml.sax.saxutils import escape
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.utils import ImageReader
from reportlab.platypus import SimpleDocTemplate,Paragraph,Spacer,Table,TableStyle
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from pathlib import Path
import os

FONT=os.environ.get('GW_FONT','/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf')
if Path(FONT).is_file():pdfmetrics.registerFont(TTFont('GW',FONT))
face='GW' if 'GW' in pdfmetrics.getRegisteredFontNames() else 'Helvetica'

def render(v):
    buf=BytesIO()
    doc=SimpleDocTemplate(buf,pagesize=A4,leftMargin=42,rightMargin=42,topMargin=107,bottomMargin=82,title=v['number'])
    s,b=v['seller'],v['buyer']
    accent=colors.HexColor(s['color'])
    def bar(c,d):
        c.saveState()
        c.setFillColor(colors.HexColor('#112e40'));c.rect(0,766,596,76,fill=1,stroke=0)
        c.setFillColor(colors.white);c.setFont(face,19);c.drawString(43,801,'Testrechnung')
        c.setFont(face,10);c.drawString(43,782,v['number']+'   /   '+v['job'])
        if s.get('logo'):c.drawImage(ImageReader(BytesIO(b64decode(s['logo']))),394,777,157,49,preserveAspectRatio=True,mask='auto')
        c.setFillColor(accent);c.rect(42,65,511,2,fill=1,stroke=0)
        c.setFont(face,9);c.setFillColor(colors.HexColor('#314751'))
        c.drawString(42,44,'TESTDATEN   /   Keine Zahlungsaufforderung')
        c.drawRightString(552,44,'Seite '+str(d.page));c.restoreState()
    def p(t,size=10):return Paragraph(escape(str(t)).replace('\n','<br/>'),ParagraphStyle('gw',fontName=face,fontSize=size,leading=size*1.5,textColor=colors.HexColor('#193241')))
    def address(a):return p(a['name']+'\n'+a['street']+'\n'+a['zip']+' '+a['city']+'\n'+a['email'])
    def fmt(x):return f'{x//100:,}'.replace(',','.')+f',{x%100:02d} EUR'
    def day(x):return '.'.join(x.split('-')[::-1])
    overview=Table([[p('Rechnungssteller',12),p('Empfänger',12)],[address(s),address(b)]],colWidths=[255,255],style=[('VALIGN',(0,0),(-1,-1),'TOP')])
    totals=Table([[k,fmt(v[t])] for k,t in [('Netto','net'),('Umsatzsteuer 19 %','tax'),('Gesamtbetrag','total')]],colWidths=[310,200],style=[('FONTNAME',(0,0),(-1,-1),face),('ALIGN',(1,0),(1,-1),'RIGHT'),('BACKGROUND',(0,-1),(-1,-1),colors.HexColor('#e1f2ee')),('FONTSIZE',(0,-1),(-1,-1),13),('TOPPADDING',(0,0),(-1,-1),10),('BOTTOMPADDING',(0,0),(-1,-1),10)])
    doc.build([overview,Spacer(1,16),p('USt-IdNr. '+s['vat']+'   ·   Telefon '+s['phone']),Spacer(1,16),p('Erstellt am '+day(v['issued'])+'   ·   Leistung am '+day(v['service'])+'   ·   Testfälligkeit '+day(v['due'])),Spacer(1,24),p('Leistung · 1 Stück',13),Spacer(1,5),p(v['description']),Spacer(1,20),totals],onFirstPage=bar,onLaterPages=bar)
    return buf.getvalue()
