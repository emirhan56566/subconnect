from billing import invoice,letter
from invoice_pdf import render
from pathlib import Path
from base64 import b64encode
from datetime import date
import json
s=dict(name='Muster Vermittlung GmbH',street='Musterweg 1',city='Neuwied',zip='56566',email='test@example.invalid',color='#087465',vat='DE000000000',iban='DE'+'0'*20,phone='000000')
buyer={**s,'name':'Beispiel Malerbetrieb GmbH','email':'betrieb@example.invalid'}
v=invoice('TEST-2026-000001','AU-2026-000001',s,buyer,60000,'2026-12-20','Vermittlung Malerarbeiten · fiktiver Testfall',date(2026,12,21))
files={ext:b64encode(blob).decode() for ext,blob in [('xml',v['xml'].encode()),('pdf',render(v)),('eml',letter(v))]}
Path('Gewerkora-R80-Demo.html').write_text(Path('preview.template').read_text().replace('FILES_HERE',json.dumps(files)))
