from datetime import date,timedelta
from decimal import Decimal,ROUND_HALF_UP
from email.message import EmailMessage
from email import policy
from email.parser import BytesParser
from email.utils import parseaddr
from xml.etree import ElementTree as X
import re,hashlib,imaplib,ssl,os,base64,io,csv,json
D=Decimal
def money(c):return str((D(c)/100).quantize(D('.01')))
def cents(v):
    s=str(v).strip().replace(',','.')
    if not re.fullmatch(r'\d{1,8}(\.\d{1,2})?',s) or D(s)<=0:raise ValueError('Positiven EUR-Betrag mit höchstens zwei Nachkommastellen angeben')
    return int(D(s)*100)
def email_ok(e):
    if not re.fullmatch(r'[A-Za-z0-9_.+%-]+@[A-Za-z0-9.-]+\.[a-zA-Z]{2,}',e):raise ValueError('E-Mail-Adresse prüfen')
    return e.lower()
def invoice(num,job,seller,client,amount,service,desc,issued):
    if date.fromisoformat(service)>issued:raise ValueError('Leistungsdatum prüfen')
    for party in [seller,client]:
        for k in ['name','street','zip','city','email']:
            if not party.get(k,'').strip():raise ValueError('Stammdaten fehlen · '+k)
        email_ok(party['email'])
    if not re.fullmatch('DE[0-9]{9}',seller.get('vat','')):raise ValueError('USt-IdNr. für dieses Testprofil fehlt')
    tax=int((D(amount)*D('.19')).quantize(D(1),rounding=ROUND_HALF_UP))
    total=amount+tax
    due=issued+timedelta(days=14)
    base='urn:oasis:names:specification:ubl:schema:xsd:'
    ns={'':base+'Invoice-2','a':base+'CommonAggregateComponents-2','b':base+'CommonBasicComponents-2'}
    for p,u in ns.items():X.register_namespace(p,u)
    doc=X.Element('{'+ns['']+'}Invoice')
    def put(parent,key,value=None,**attrs):
        x=X.SubElement(parent,'{'+ns['a' if value is None else 'b']+'}'+key,attrs)
        if value is not None:x.text=str(value)
        return x
    def eur(p,k,c):put(p,k,money(c),currencyID='EUR')
    put(doc,'UBLVersionID','2.1')
    put(doc,'CustomizationID','urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0')
    put(doc,'ProfileID','urn:fdc:peppol.eu:2017:poacc:billing:01:1.0')
    for k,v in [('ID',num),('IssueDate',issued),('DueDate',due),('InvoiceTypeCode','380'),('Note','TEST – keine Zahlungsaufforderung'),('DocumentCurrencyCode','EUR'),('BuyerReference',job)]:put(doc,k,v)
    for role,party in [('Supplier',seller),('Customer',client)]:
        a=put(put(doc,'Accounting'+role+'Party'),'Party')
        put(a,'EndpointID',party['email'],schemeID='EM')
        address=put(a,'PostalAddress')
        for k,v in [('StreetName','street'),('CityName','city'),('PostalZone','zip')]:put(address,k,party[v])
        put(put(address,'Country'),'IdentificationCode','DE')
        if role=='Supplier':
            b=put(a,'PartyTaxScheme');put(b,'CompanyID',seller['vat']);put(put(b,'TaxScheme'),'ID','VAT')
        put(put(a,'PartyLegalEntity'),'RegistrationName',party['name'])
        if role=='Supplier':
            contact=put(a,'Contact');put(contact,'Name',party['name']);put(contact,'Telephone',party['phone']);put(contact,'ElectronicMail',party['email'])
    put(put(doc,'Delivery'),'ActualDeliveryDate',service)
    pm=put(doc,'PaymentMeans');put(pm,'PaymentMeansCode','58');put(pm,'PaymentID',num)
    put(put(pm,'PayeeFinancialAccount'),'ID',seller['iban'])
    def rate(x):
        put(x,'ID','S');put(x,'Percent','19');put(put(x,'TaxScheme'),'ID','VAT')
    t=put(doc,'TaxTotal');eur(t,'TaxAmount',tax);s=put(t,'TaxSubtotal');eur(s,'TaxableAmount',amount);eur(s,'TaxAmount',tax);rate(put(s,'TaxCategory'))
    totals=put(doc,'LegalMonetaryTotal')
    for k,v in [('LineExtensionAmount',amount),('TaxExclusiveAmount',amount),('TaxInclusiveAmount',total),('PayableAmount',total)]:eur(totals,k,v)
    ln=put(doc,'InvoiceLine');put(ln,'ID',1);put(ln,'InvoicedQuantity',1,unitCode='C62');eur(ln,'LineExtensionAmount',amount)
    it=put(ln,'Item');put(it,'Name',desc);rate(put(it,'ClassifiedTaxCategory'));eur(put(ln,'Price'),'PriceAmount',amount)
    xml=X.tostring(doc,encoding='utf-8',xml_declaration=True)
    X.fromstring(xml)
    return dict(number=num,job=job,net=amount,tax=tax,total=total,due=str(due),service=service,issued=str(issued),description=desc,seller=seller,buyer=client,xml=xml.decode())

def letter(inv):
    m=EmailMessage(policy=policy.SMTP);m['From']=email_ok(inv['seller']['email']);m['To']=email_ok(inv['buyer']['email'])
    m['Subject']='[TEST] '+inv['job']+' · '+inv['number']
    m['Message-ID']='<'+hashlib.sha256(inv['xml'].encode()).hexdigest()+'@test.invalid>'
    m.set_content('Gewerkora · Testlauf ohne Zahlungsaufforderung.\n'+inv['description']+'\nGesamt '+money(inv['total'])+' EUR')
    m.add_attachment(inv['xml'].encode(),maintype='application',subtype='xml',filename=inv['number']+'.xml')
    from invoice_pdf import render
    m.add_attachment(render(inv),maintype='application',subtype='pdf',filename=inv['number']+'.pdf')
    return m.as_bytes()

def parse_mail(raw,jobs):
    m=BytesParser(policy=policy.default).parsebytes(raw)
    sender=parseaddr(str(m.get('From','')))[1].lower()
    body=m.get_body(preferencelist=('plain',))
    text=body.get_content() if body else ''
    subject=str(m.get('subject',''))
    codes=set(re.findall(r'\b(?:AN|AU)-\d{4}-\d{6,}\b',subject+'\n'+text,re.I))
    codes={c.upper() for c in codes}
    job=next(iter(codes)) if len(codes)==1 else ''
    if not sender or jobs.get(job,'').lower()!=sender:job=''
    return dict(job=job,sender=sender,subject=subject[:300],body=text[:12000],attachments=[a.get_filename() or 'Anlage' for a in m.iter_attachments()],status='Vorschlag' if job else 'Manuell prüfen')

def inbox():
    # Separate test mailbox only, no flag changes.
    with imaplib.IMAP4_SSL(os.environ['GW_IMAP_HOST'],ssl_context=ssl.create_default_context(),timeout=20) as c:
        c.login(os.environ['GW_IMAP_USER'],os.environ['GW_IMAP_PASSWORD'])
        if c.select('INBOX',readonly=True)[0]!='OK':raise ValueError('Postfach nicht verfügbar')
        status,data=c.uid('search',None,'ALL')
        if status!='OK':raise ValueError('Suche fehlgeschlagen')
        for uid in data[0].split()[-50:]:
            status,items=c.uid('fetch',uid,'(RFC822.SIZE)')
            if status!='OK' or int(re.search(rb'RFC822.SIZE (\d+)',items[0])[1])>5000000:continue
            status,items=c.uid('fetch',uid,'(BODY.PEEK[])')
            if status=='OK' and isinstance(items[0],tuple):yield items[0][1]

def reply_test(message,job,seller,recipient,text):
    if message.get('status')!='Bestätigt' or message['sender']!=email_ok(recipient):raise ValueError('Zuordnung und Absender prüfen')
    draft=EmailMessage(policy=policy.SMTP)
    draft['From']=email_ok(seller);draft['To']=email_ok(recipient)
    draft['Subject']='[TEST] '+job+' · Antwort auf '+' '.join(message['subject'].split())[:155]
    draft['X-Unsent']='1'
    draft.set_content('Lokaler Testentwurf. Kein Versand.\n\n'+text)
    return draft.as_bytes()
