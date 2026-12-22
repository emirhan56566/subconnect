"""Loopback delivery only. The envelope never contains a customer address."""
import smtplib,base64,os,subprocess,tempfile
from pathlib import Path
import core as g

def deliver(c,transport=smtplib.SMTP):
    with c:keys=list(g.allof(c,'outbox'))
    for k in keys:
        with c:
            if not hasattr(c,'sql'):c.execute('begin immediate')
            item=g.get(c,'outbox',k)
            if item.get('state')!='Testausgang' or g.get(c,'paid',k):continue
            inv=g.get(c,'invoice',k)
            if g.get(c,'approved',k).get('checksum')!=g.digest(inv['xml'].encode()):raise ValueError('Freigabe prüfen')
            raw=base64.b64decode(item['eml'])
            item['state']='Zustellung ungeklärt · Testpostfach prüfen'
            g.save(c,'outbox',k,item,True)
        with transport('127.0.0.1',1025,timeout=10) as smtp:
            smtp.sendmail('sender@example.invalid',['sink@example.invalid'],raw)
        with c:
            item['state']='Vom lokalen Testserver angenommen'
            g.save(c,'outbox',k,item,True)

def sign_test(c,job,pdf,dest):
    if not g.get(c,'jobs',g.validcode(job)):raise ValueError('Testauftrag fehlt')
    raw=Path(pdf).read_bytes()
    if not raw.startswith(b'%PDF-') or len(raw)>10000000:raise ValueError('PDF prüfen')
    result=subprocess.run(['openssl','cms','-sign','-binary','-outform','DER','-signer',os.environ['GW_TEST_CERT'],'-inkey',os.environ['GW_TEST_KEY']],input=raw,stdout=subprocess.PIPE,timeout=60,check=True)
    from contextlib import nullcontext
    with (nullcontext() if hasattr(c,'sql') or c.in_transaction else c):
        check=g.verify_signature(c,job,raw,result.stdout)
        with Path(dest).open('xb') as f:f.write(result.stdout)
    return check
