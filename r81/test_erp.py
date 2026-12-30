"""Loopback HTTP test using the current gw_team_26 contract, no real users or sends."""
import json,threading,tempfile,uuid,base64,re
from pathlib import Path
import urllib.request as web
from urllib.error import HTTPError
import erp,server,core as g
from datetime import timedelta

def run(root,setup=None):
    erp.DB=Path(root)/'private.db'
    owner,staff,viewer=[str(uuid.uuid4()) for _ in range(3)]
    job,other=[str(uuid.uuid4()) for _ in range(2)]
    if setup:setup(job,other)
    an='AN-2026-000001';au='AU-2026-000001';second='AU-2026-000002'
    end=str(g.today()+timedelta(days=20))
    cases={j:dict(pilot=False,closed=False,numbers={'inquiry':{'code':an}} if j==job else {'order':{'code':second}},
             intake={'title':'Streichen','sector':'Maler','region':'Neuwied'},proof={'id':81,'title':'Leistung','body':'Nachweis 1'},report={'id':82},
             lv={'positions':[{'title':'Wand','quantity':'10','unit':'m²'}]},candidates=[{'name':'Fiktiv GmbH'}]) for j in (job,other)}
    blocked=set()
    def gateway(key,op,params):
        if key in blocked or key not in [owner,staff,viewer]:raise PermissionError
        if op=='overview':return dict(actor=key,owner=key==owner,people=[dict(uid=key,passed=True,active=True,released=True,cfg={'role':'Projektleitung'})])
        assert op=='case'
        steps=[dict(key=k,right=('read' if key in (owner,viewer) else 'direct'),done=True) for k in ['request','proof','report','lv_created','fee','commission','invoice','offers','decision','compare']]
        return dict(cases[params['job']],steps=steps)
    http=erp.ThreadingHTTPServer(('127.0.0.1',0),erp.Handler)
    http.gateway=gateway
    server.HOST='127.0.0.1:'+str(http.server_port);server.ORIGIN='http://'+server.HOST
    threading.Thread(target=http.serve_forever,daemon=True).start()
    def post(op,actor=owner,j=job,expected=200,origin=server.ORIGIN,**data):
        req=web.Request(server.ORIGIN+'/erp-api',data=json.dumps(dict(job=j,op=op,data=data)).encode(),
          headers={'Content-Type':'application/json','Authorization':'Bearer '+actor,'Origin':origin})
        try:
            with web.urlopen(req) as r:status=r.status;v=json.load(r)
        except HTTPError as e:status=e.code;v=json.load(e)
        assert status==expected,(op,status,v.get('error'))
        return v.get('ok')
    try:
        html=web.urlopen(server.ORIGIN).read().decode()
        assert re.search(r'name="gw-release" content="[^"]+-R[0-9]+-ONLINE-[a-f0-9]{16}"',html)
        style=re.search('href="(workspace-[a-f0-9]{16}.css)"',html)[1]
        with web.urlopen(server.ORIGIN+'/'+style) as css:
            assert css.headers.get_content_type()=='text/css' and b'#board140' in css.read()
        asset=re.search('src="(marketplace-staging-[a-f0-9]{16}.js)"',html)[1]
        js=web.urlopen(server.ORIGIN+'/'+asset).read().decode()
        assert all(t in js for t in ['erp_81','data-gw81','/erp-api','class Operations81','proof81','r26_people'])
        for path in ['/r81/erp.py','/api','/private.db']:
            try:web.urlopen(server.ORIGIN+path);raise AssertionError(path)
            except HTTPError as e:assert e.code==404
        post('snapshot',actor='no',expected=403);post('snapshot',origin='https://example.invalid',expected=403)
        post('snapshot',staff,'',403)
        print('OK · ERP-Build, HTTP, Ressourcenfreigabe, Herkunft und Sitzung')
        party=dict(name='Fiktiv',street='Testweg 1',zip='56566',city='Neuwied',email='test@example.invalid')
        post('profile',j='',**party,phone='123',vat='DE000000000',iban='DE'+'0'*20,color='#125544')
        post('jobs',**party,trade='Maler',region='Neuwied')
        post('jobs',j=other,**party,trade='Maler',region='Neuwied')
        post('tender',staff,text='Wand;10;m²',end=end)
        post('partner',firm='A',trade='Maler',region='Neuwied',slots='2',end=end,proof='Testfreigabe A')
        post('bid',staff,firm='A',rates='25')
        assert post('snapshot',staff)['context']['code']==an
        cases[job]['numbers']['order']={'code':au}
        assert post('snapshot')['context']['linked']
        assert post('compare',staff)[0]['total']==25000
        assert list(post('snapshot',staff)['jobs'])==[au]
        post('award',staff,firm='A',note='Interne Testauswahl')
        print('OK · Wechsel AN zu AU mit unverändertem LV, Angebot und Aktenzuweisung')
        post('proof81',viewer,expected=403)
        k=post('proof81',staff);post('proof81',staff,expected=400)
        post('review',staff,expected=400,docid=k,choice='Freigegeben',note='Test')
        post('review',docid=k,choice='Freigegeben',note='Test')
        post('download',staff,other,403,type='docs',key=k)
        assert not post('snapshot',staff,other)['docs']
        assert base64.b64decode(post('download',staff,type='docs',key=k)['file']).startswith(b'%PDF')
        post('handover',status='Geprüft',proof='Abnahme geprüft')
        cal=dict(docid=k,value='10000',fixed='200',rate='4',date=str(g.today()),note='Test')
        cases[job]['proof']['id']=95;post('commission',expected=400,**cal)
        cases[job]['proof']['id']=81
        n=post('commission',staff,**cal)
        assert post('snapshot')['invoice'][n]['total']==71400
        post('commission',expected=400,**cal)
        post('approve',number=n,email=party['email'])
        blocked.add(staff);post('download',staff,expected=403,type='docs',key=k)
        cases[job]['closed']=True;post('award',expected=403)
        cases[job]['pilot']=True;post('snapshot',expected=403)
        print('OK · Originalversion, Vier-Augen-Prüfung, Testprovision, Doppelabrechnung, Widerruf, Pilot- und Abschlusssperre')
    finally:http.shutdown();http.server_close()
if __name__=='__main__':
    import os;os.environ['GW_STORAGE']='sqlite'
    with tempfile.TemporaryDirectory() as root:run(root)
