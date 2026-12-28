# Local simulated sign-in, intercepted APIs and fake company. No remote writes.
from pathlib import Path
exec(Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0])
p.on('dialog',lambda d:d.accept())
p.set_default_timeout(4500)
ev("""()=>{
 ownerSessionCheck=async()=>{}
 window.log220=[]
 const message={id:'a',job:'j',subject:'Anfrage',body:'Text <img src=x>',state:'Eingang',address:'test@example.org',created:'2026-12-01',history:[{state:'Eingang'}]}
 const rows={mail:[message],tender:[{id:'lot',title:'Gewerk',trade:'Bau',region:'Koblenz',deadline:'2026-12-30',bids:[{partner:'p',state:'Angebot',prices:[5000],total:10000,valid:'2027-01-01',name:'Test'}],lines:[{qty:2,unit:'m',name:'Leistung'}]}],finance:[{id:1,rev:3,num:'GW-TEST-2026-1',state:'sent',due:'2026-12-10',gross:10000,paid:0,credit:0}]}
 window.fetch=async(url,o)=>{
 const d=JSON.parse(o.body);log220.push(d)
 return new Response(JSON.stringify(d.op==='suggest'?{matches:[{id:'j',sender:true,exact:true,title:'Test'}]}:d.op==='read'?{today:'2026-12-24',test:true,events:[],rows:rows[d.p.section]}:d.p_op==='list'?{messages:[message],files:[]}:{saved:true,test:true}))
 }
}""")
def do(name):p.locator('#desk220 [data-do="'+name+'"]').first.click()
def widths():
 for w in [320,390,768,1024,1440]:
  p.set_viewport_size(dict(width=w,height=820))
  assert ev("()=>{const x=document.querySelector('#desk220');return x.scrollWidth<=x.clientWidth+1}"),w
def send(action):
 p.locator('#desk220 [data-act='+action+'] button:not([type=button])').click()
 p.locator('#desk220 output').filter(has_text='gespeichert').wait_for()
def upload(name,filename,data):
 p.locator('#desk220 [name='+name+']').set_input_files({'name':filename,'mimeType':'application/octet-stream','buffer':data.encode()})
p.locator('[data-gw-group=Finanzwesen] summary').click()
p.get_by_text('Zahlungsabgleich & E-Rechnungen',exact=True).first.click()
p.locator('#desk220 table').first.wait_for()
widths()
do('bank')
upload('bank','test.csv','ID;Datum;Betrag;Verwendungszweck\nT1;2026-12-01;45,00;GW-TEST-2026-1')
do('split')
assert p.locator('#desk220 [name=b1]').input_value()=='45.00'
send('book')
assert ev("log220.find(x=>x.op==='reconcile').p.items[0].cents")==4500
do('bills')
upload('receipt','test.xml','<Invoice><ID>123</ID><IssueDate>2026-12-10</IssueDate><DocumentCurrencyCode>EUR</DocumentCurrencyCode><AccountingSupplierParty><Name>Test</Name></AccountingSupplierParty><LegalMonetaryTotal><TaxInclusiveAmount>119</TaxInclusiveAmount><PayableAmount>119.00</PayableAmount></LegalMonetaryTotal><InvoiceLine/></Invoice>')
do('receive')
p.locator('#desk220 output').filter(has_text='gespeichert').wait_for()
do('exit')
ev("start220('mail','',{job:'j',message:'a',note:'Geprüfter Entwurf'})")
draft=p.locator('#desk220 [data-act=reply] textarea')
draft.wait_for()
assert draft.input_value()=='Geprüfter Entwurf'
assert not ev("log220.some(x=>x.p_op==='out')")
do('exit')
ev("start220('mail')")
do('incoming')
upload('eml','test.eml','From: Muster <test@example.org>\r\nMessage-ID: <A1@example.org>\r\nSubject: ANF-123\r\n\r\nTestanfrage')
from playwright.sync_api import expect
expect(p.locator('#desk220 [name=address]')).to_have_value('test@example.org')
do('suggest')
send('incoming')
assert ev("log220.find(x=>x.op==='incoming').p.job")=='j'
do('thread')
assert p.locator('#desk220 pre img').count()==0
widths()
p.locator('#desk220 textarea').fill('Antwort')
send('reply')
assert ev("log220.find(x=>x.p_op==='out').p_data.parent")=='a'
do('exit')
ev("start220('tender')")
p.locator('#desk220 textarea').fill('Testgrund')
widths()
send('decision')
do('xml')
upload('gaeb','test.x84','<GAEB><DP>84</DP><Item ID="1"><Qty>2.5</Qty><QU>m</QU><UP>1.23400</UP></Item></GAEB>')
p.locator('#desk220 table').wait_for()
assert '3,09' in p.locator('#desk220 table').inner_text()
with p.expect_download() as dl:do('excel')
assert dl.value.path().read_bytes().startswith(b'PK')
assert ev("""bank220('<Document><Ntry><Amt Ccy="EUR">13.45</Amt><Sts>BOOK</Sts><CdtDbtInd>DBIT</CdtDbtInd><BookgDt><Dt>2026-12-01</Dt></BookgDt><NtryRef>123</NtryRef></Ntry></Document>')[0].amount""")==-1345
assert ev("""invoice220('<CrossIndustryInvoice><ExchangedDocument><ID>T1</ID><DateTimeString>20261205</DateTimeString></ExchangedDocument><SellerTradeParty><Name>Test</Name></SellerTradeParty><InvoiceCurrencyCode>EUR</InvoiceCurrencyCode><SpecifiedTradeSettlementHeaderMonetarySummation><GrandTotalAmount>1</GrandTotalAmount><DuePayableAmount>1</DuePayableAmount></SpecifiedTradeSettlementHeaderMonetarySummation><IncludedSupplyChainTradeLineItem/></CrossIndustryInvoice>').cents""")==100
assert not errors,errors
print('PASS R220 three desks · CSV, camt, UBL, CII, reply, decision, GAEB, XLSX, five widths')
b.close();pw.stop()
