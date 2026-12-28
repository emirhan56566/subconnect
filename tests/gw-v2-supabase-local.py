"""Actual local Supabase Auth + Edge + Postgres integration. Never contacts hosted Supabase."""
import json, os, subprocess, time, urllib.request, urllib.error, uuid
base=os.environ["GW_LOCAL_API"]
key=os.environ["GW_LOCAL_KEY"]
db=os.environ["GW_LOCAL_DB"]
api_port=int(os.environ.get("GW_EXPECT_API_PORT","54321")); db_port=int(os.environ.get("GW_EXPECT_DB_PORT","54322"))
assert base in (f"http://127.0.0.1:{api_port}",f"http://localhost:{api_port}")
assert f"@127.0.0.1:{db_port}/" in db or f"@localhost:{db_port}/" in db
origin="http://127.0.0.1:8765"
def req(path, payload=None, token=None, expected=200):
    headers={"apikey":key,"Content-Type":"application/json","Origin":origin}
    if token: headers["Authorization"]="Bearer "+token
    data=json.dumps(payload).encode() if payload is not None else None
    r=urllib.request.Request(base+path,data=data,headers=headers)
    try:
        with urllib.request.urlopen(r,timeout=15) as result:
            status=result.status
            text=result.read().decode()
    except urllib.error.HTTPError as e:
        status=e.code
        text=e.read().decode()
    assert status==expected,(path,status,expected,text[:180])
    return json.loads(text) if text else None
def api(action,data=None,token=None,expected=200):
    return req("/functions/v1/gw-v2",{"action":action,"data":data or {}},token,expected)
# Readiness probe; the actual endpoint must respond with the real schema.
for i in range(20):
    try:
        assert api("public_market")==[]
        break
    except Exception:
        if i==19: raise
        time.sleep(2)
pw="Local-fixture-Password123!"
def account(label):
    email=label+"-"+uuid.uuid4().hex[:8]+"@example.com"
    signup=req("/auth/v1/signup",{"email":email,"password":pw})
    # Local Supabase default disables email confirmation; this is real Auth,
    # but production SMTP/confirmation email delivery is a separate test.
    uid=(signup.get("user") or signup)["id"]
    login=req("/auth/v1/token?grant_type=password",{"email":email,"password":pw})
    token=login["access_token"]
    user=req("/auth/v1/user",token=token)
    assert user["id"]==uid and user.get("email_confirmed_at")
    return uid,token
owner_id,owner=account("owner")
_,buyer=account("buyer")
_,supplier=account("supplier")
subprocess.run(["psql",db,"-v","ON_ERROR_STOP=1","-c","insert into gewerkora_v2.owner_identity(user_id) values ('"+str(uuid.UUID(owner_id))+"')"],check=True,stdout=subprocess.DEVNULL)
assert api("me",token=owner)["owner"] is True
assert api("me",token=buyer)["owner"] is False
api("me",token="invalid.token",expected=401)
bid=api("register",{"name":"Fixture buyer","sector":"cleaning","region":"Koblenz","email":"spoof@example.invalid"},buyer)["id"]
sid=api("register",{"name":"Fixture supplier","sector":"cleaning","region":"Koblenz"},supplier)["id"]
api("approve_company",{"id":bid},buyer,expected=400)
api("approve_company",{"id":bid},owner)
api("approve_company",{"id":sid},owner)
jid=api("submit",{"title":"Local integration fixture","sector":"cleaning","region":"Koblenz","description":"No real job","budget_cents":500000},buyer)["id"]
assert api("public_market")==[]
api("publish",{"id":jid,"fee_bps":500},owner)
assert len(api("public_market"))==1
assert len(api("notifications",token=supplier))==1
off=api("offer",{"id":jid,"amount_cents":500000,"description":"Fixture offer","terms_version":"STAGING-v1","accept":True},supplier)["id"]
api("select",{"id":jid,"offer_id":off,"evidence":"fixture"},buyer)
api("approve_award",{"id":jid},owner)
api("confirm",{"id":jid,"side":"buyer","evidence":"fixture"},buyer)
api("confirm",{"id":jid,"side":"supplier","evidence":"fixture"},supplier)
assert api("detail",{"id":jid},supplier)["commission"]["amount_cents"]==25000
api("release",{"id":jid},owner,expected=400)
print("Actual local Supabase signup, password login, verified user identity, Edge RPC, DB persistence, matching, award and unpaid-contact guard passed. No hosted account, SMTP delivery or real payment tested.")

# End-to-end real TED -> verified secret-protected worker -> actual Postgres.
def worker(secret,expected=200):
    r=urllib.request.Request(base+"/functions/v1/gw-v2/import-ted",data=b"{}",headers={"apikey":key,"Content-Type":"application/json","x-gw-import-secret":secret})
    try:
        with urllib.request.urlopen(r,timeout=60) as response:
            status=response.status
            text=response.read().decode()
    except urllib.error.HTTPError as e:
        status=e.code
        text=e.read().decode()
    assert status==expected,(status,expected,text[:180])
    return json.loads(text)
worker("wrong-test-secret",403)
imported=worker("local-fixture-import-secret-not-for-production")
assert imported["imported"]>0,imported
count=int(subprocess.check_output(["psql",db,"-At","-c","select count(*) from gewerkora_v2.jobs where kind='information' and fee_bps=0 and status='pending'"],text=True).strip())
assert count==imported["imported"]
assert all(j["kind"]!="information" for j in api("public_market"))
print("Actual TED worker: "+str(count)+" public notices stored privately with zero commission and pending owner approval. Wrong worker secret rejected. No notice published.")
