"""Public staging transport. ERP authorization is checked anew on each call."""
import os, json, re, secrets, threading
from http import HTTPStatus
import erp
from erp import g, store

ORIGIN='https://gewerkora-staging.onrender.com'
limited=threading.BoundedSemaphore(2)
def configure():
    if store.backend()!='supabase' or os.getenv('GW_LOCAL_SMTP'):
        raise RuntimeError('Testbetrieb erfordert Supabase ohne Versand')
    if not os.environ['GW_PUBLIC_SUPABASE_KEY'].startswith('sb_publishable_'):
        raise RuntimeError('Staging key required')
    password=os.environ.pop('GW_API_PASSWORD')
    if not re.fullmatch('[a-f0-9]{64}',password):
        raise RuntimeError('Staging login required')
    for num in (1,0,2,3,4):
        host=f'aws-{num}-eu-central-1.pooler.supabase.com'
        user='gw90_api.'+store.REF
        os.environ['GW_DATABASE_URL']=f'postgresql://{user}:{password}@{host}:5432/postgres'
        try:
            with store.session(erp.DB) as db:
                if not g.get(db,'meta','id'):
                    g.save(db,'meta','id',dict(uuid=secrets.token_hex(16)))
                assert db.sql('select current_user').fetchone()[0]=='gw83_writer'
            print('Staging database ready',num,flush=True)
            return
        except Exception as exc:
            detail=str(exc).lower()
            reason=next((x for x in ('tenant or user not found','password authentication failed','certificate verify failed','timeout','permission denied','could not translate','network is unreachable','connection refused','ssl error') if x in detail),'unavailable')
            print('Staging connection',num,type(exc).__name__,reason,flush=True)
    raise RuntimeError('Staging storage unavailable')

def application(env,start):
    origin=env.get('HTTP_ORIGIN')
    if origin not in (ORIGIN,'https://gewerkora.com','https://www.gewerkora.com'):origin=None
    def reply(status,data=None):
        body=json.dumps(data).encode() if data is not None else b''
        headers=[('Content-Type','application/json'),('Content-Length',str(len(body))),('Cache-Control','no-store'),('X-Content-Type-Options','nosniff'),('Vary','Origin')]
        if origin:
            headers.extend([('Access-Control-Allow-Origin',origin),('Access-Control-Allow-Headers','Authorization, Content-Type'),('Access-Control-Allow-Methods','POST, OPTIONS'),('Access-Control-Max-Age','600')])
        start(str(status)+' '+HTTPStatus(status).phrase,headers)
        return [body]
    method,path=env['REQUEST_METHOD'],env['PATH_INFO']
    if path=='/health' and method=='GET':
        return reply(200,dict(api='R83',release='R670',ui='separate',mode='test',commit=os.environ.get('RENDER_GIT_COMMIT','')[:12]))
    if path!='/erp-api':return reply(404,{})
    if not origin:return reply(403,{})
    if method=='OPTIONS':return reply(204)
    if method!='POST':return reply(405,{})
    if env.get('CONTENT_TYPE','').split(';')[0]!='application/json':return reply(415,{})
    auth=env.get('HTTP_AUTHORIZATION','')
    if not re.fullmatch(r'Bearer [a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+',auth) or len(auth)>8199:return reply(403,{})
    if not limited.acquire(False):return reply(429,dict(error='Dienst belegt. Bitte kurz warten.'))
    try:
        n=int(env.get('CONTENT_LENGTH') or 0)
        if not 0<n<=erp.server.LIMIT:return reply(413,dict(error='Dateigröße prüfen.'))
        obj=json.loads(env['wsgi.input'].read(n))
        if not isinstance(obj,dict) or not isinstance(obj.get('data'),dict) or not all(isinstance(obj.get(k),str) for k in ('job','op')):return reply(400,{})
        value=erp.call(auth[7:],obj['job'],obj['op'],obj['data'])
        if isinstance(value,bytes):value={'file':g.enc(value)}
        return reply(200,{'ok':value})
    except PermissionError:return reply(403,dict(error='Zugriff gesperrt'))
    except ValueError as ex:return reply(400,dict(error=str(ex)[:155]))
    except Exception as ex:
        print('Operation unavailable',type(ex).__name__,flush=True)
        return reply(503,dict(error='ERP-Dienst vorübergehend nicht verfügbar.'))
    finally:limited.release()

if __name__=='hosted':
    configure()
