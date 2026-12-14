"""Browser smoke/E2E fixtures; never contacts real Supabase or external APIs."""
import json
from playwright.sync_api import sync_playwright, expect
BASE="http://127.0.0.1:8765"
with sync_playwright() as p:
    browser=p.chromium.launch(headless=True)
    page=browser.new_page(viewport={"width":390,"height":844})
    errors=[]
    page.on("pageerror",lambda e: errors.append(str(e)))
    page.goto(BASE+"/marketplace-preview.html")
    expect(page.get_by_text("32 Workflow-Tests bestanden")).to_be_visible()
    expect(page.get_by_text("Muster: Büroreinigung",exact=True)).to_be_visible()
    page.locator("#actor").select_option(label="Muster Fachbetrieb GmbH · freigegeben")
    page.get_by_role("button",name="Details ansehen").first.click()
    page.locator("input[name=amount]").fill("5000")
    page.locator("textarea[name=description]").fill("Fiktives Testangebot")
    page.locator("input[name=accept]").check()
    page.get_by_role("button",name="Demo-Angebot senden").click()
    expect(page.get_by_text("Fiktives Testangebot",exact=True)).to_be_visible()
    page.locator("#actor").select_option(label="Muster Auftraggeber GmbH · freigegeben")
    page.get_by_role("button",name="Mein Unternehmen").click()
    page.get_by_role("button",name="Details ansehen").first.click()
    page.get_by_role("button",name="Angebot auswählen",exact=True).click()
    page.locator("#actor").select_option("owner")
    page.get_by_role("button",name="Freigabezentrale").click()
    page.get_by_role("button",name="Vergabe freigeben",exact=True).click()
    expect(page.get_by_text("Vergabe freigegeben",exact=False).first).to_be_visible()
    page.goto(BASE+"/marketplace-staging.html")
    expect(page.get_by_text("Staging ist noch nicht verbunden. Keine Anmeldung möglich.")).to_be_visible()
    page.locator("#gw-menu").click()
    page.locator("#lang").select_option("en")
    expect(page.get_by_text("Staging is not connected yet. Sign-in unavailable.")).to_be_visible()
    page.locator("#gw-menu").click()
    page.locator("#lang").select_option("fr")
    expect(page.get_by_text("Le serveur de test n’est pas encore connecté.")).to_be_visible()
    page.locator("#gw-menu").click()
    page.locator("#lang").select_option("ru")
    expect(page.get_by_text("Тестовый сервер пока не подключён.")).to_be_visible()
    # Mock HTTP contract, not live Auth: test browser requests and rendering.
    seen=[]
    def mock(route):
        req=route.request
        if req.method=="OPTIONS":
            route.fulfill(status=204,headers={"access-control-allow-origin":"*","access-control-allow-methods":"POST, OPTIONS","access-control-allow-headers":"apikey, content-type, authorization"})
            return
        data=req.post_data_json
        seen.append((req.url,data))
        if "/auth/v1/signup" in req.url: result={"user":{"id":"fixture"}}
        elif "/auth/v1/token" in req.url: result={"access_token":"fixture.token"}
        elif req.url=="https://fixture.supabase.co/rest/v1/rpc/gw_owner_actions_lock":
            assert req.method=="POST"
            assert data=={}
            assert req.headers.get("authorization")=="Bearer fixture.token"
            result=None
        elif "/auth/v1/logout" in req.url: result={}
        elif data.get("action")=="me": result={"owner":True,"company":None,"terms_version":"STAGING-v1"}
        elif data.get("action") in ("owner_companies","owner_jobs","public_market","market","notifications"): result=[]
        elif data.get("action")=="legacy_sync": result={"imported":0}
        else: raise AssertionError("Unexpected action: "+str(data))
        route.fulfill(status=200,content_type="application/json",body=json.dumps(result),headers={"access-control-allow-origin":"*"})
    page.route("https://fixture.supabase.co/**",mock)
    page.route("**/marketplace-staging-config.js",lambda r:r.fulfill(content_type="application/javascript",body='window.GW_V2_CONFIG={enabled:true,url:"https://fixture.supabase.co",publishableKey:"sb_publishable_fixture"};'))
    page.goto(BASE+"/marketplace-staging.html")
    page.locator("#gw-menu").click()
    page.locator("#lang").select_option("de")
    page.locator("#gw-menu").click()
    page.get_by_role("button",name="Registrieren",exact=True).click()
    page.locator("input[name=email]").fill("fixture@example.invalid")
    page.locator("input[name=password]").fill("FixturePassword123!")
    page.locator("form[data-form=signup] button").click()
    expect(page.get_by_text("Bestätige die E-Mail und melde dich danach an.")).to_be_visible()
    page.locator("input[name=email]").fill("fixture@example.invalid")
    page.locator("input[name=password]").fill("FixturePassword123!")
    page.locator("form[data-form=login] button").click()
    expect(page.get_by_role("heading",name="Freigabezentrale")).to_be_visible()
    page.get_by_role("button",name="Testanfragen automatisch übernehmen").click()
    expect(page.get_by_text("Vorgang gespeichert.")).to_be_visible()
    assert any(data.get("action")=="legacy_sync" for _,data in seen)
    page.locator("#gw-menu").click()
    page.locator(".nav-group summary").filter(has_text="Mein Konto").click()
    before_logout=len(seen)
    page.get_by_role("button",name="Abmelden",exact=True).click()
    expect(page.get_by_role("button",name="Anmelden",exact=True)).to_be_visible()
    logout_requests=[(url.removeprefix("https://fixture.supabase.co"),data)
                     for url,data in seen[before_logout:] if url in (
                         "https://fixture.supabase.co/rest/v1/rpc/gw_owner_actions_lock",
                         "https://fixture.supabase.co/auth/v1/logout")]
    assert logout_requests==[("/rest/v1/rpc/gw_owner_actions_lock",{}),("/auth/v1/logout",{})]
    # Owner cockpit contract fixture. This is not a real account or data write.
    jobid="00000000-0000-4000-8000-000000000001"
    fixture_work={"stage":"new","priority":"urgent","next_action":"","followup_on":None}
    fixture_notes=[]
    fixture_tasks=[]
    def mock_ops(route):
        req=route.request
        if req.method=="OPTIONS":
            route.fulfill(status=204,headers={"access-control-allow-origin":"*","access-control-allow-methods":"POST, OPTIONS","access-control-allow-headers":"apikey, content-type, authorization"})
            return
        data=req.post_data_json
        if "/auth/v1/token" in req.url: result={"access_token":"fixture.token"}
        elif data.get("action")=="me": result={"owner":True,"company":None,"terms_version":"STAGING-v1"}
        elif data.get("action")=="team":
            op=data["data"]["op"]
            if op=="identity": result={"owner":True,"staff_role":None}
            elif op=="matches": result=[]
            else: raise AssertionError(op)
        elif data.get("action")=="research":
            op=data["data"]["op"]
            if op=="suggestions": result={"items":[],"total":0,"page":1,"reason":"trade_unknown"}
            else: raise AssertionError(op)
        elif data.get("action")=="checks":
            op=data["data"]["op"]
            if op=="case": result={"checks":[],"capacity":[],"companies":[]}
            else: raise AssertionError(op)
        elif data.get("action")=="customer_portal":
            if data["data"]["op"]=="request": result={"legacy":True}
            else: raise AssertionError(data)
        elif data.get("action")=="operations":
            op=data["data"]["op"]; payload=data["data"]["payload"]
            if op=="summary": result={"cases":1,"new":1,"sos":1,"due":0,"tasks":len(fixture_tasks),"overdue_tasks":0,"candidates":0,"companies":0}
            elif op=="cases": result={"total":1,"page":1,"items":[{"id":jobid,"title":"Fiktiver SOS-Auftrag","kind":"sos","region":"PLZ 56068","status":"pending","stage":fixture_work["stage"],"priority":"urgent","open_tasks":len(fixture_tasks)}]}
            elif op=="case": result={"job":{"id":jobid,"title":"Fiktiver SOS-Auftrag","kind":"sos","region":"PLZ 56068","sector":"construction","status":"pending","description":"Test","budget_cents":None},"work":fixture_work,"contact":{"name":"Testfirma","email":"test@example.invalid"},"notes":fixture_notes,"tasks":fixture_tasks,"candidates":[],"history":[]}
            elif op=="case_save":
                fixture_work.update({k:payload[k] for k in ("stage","priority","next_action","followup_on")})
                result={"ok":True}
            elif op=="note_add":
                fixture_notes.append({"body":payload["body"],"created_at":"2026-12-12T12:00:00Z"})
                result={"ok":True}
            elif op=="task_add":
                fixture_tasks.append({"id":"00000000-0000-4000-8000-000000000002","title":payload["title"],"due_on":payload["due_on"],"done_at":None})
                result={"ok":True}
            else: raise AssertionError(op)
        else: raise AssertionError(data)
        route.fulfill(status=200,content_type="application/json",body=json.dumps(result),headers={"access-control-allow-origin":"*"})
    page.unroute("https://fixture.supabase.co/**")
    page.route("https://fixture.supabase.co/**",mock_ops)
    page.unroute("**/marketplace-staging-config.js")
    page.route("**/marketplace-staging-config.js",lambda r:r.fulfill(content_type="application/javascript",body='window.GW_V2_CONFIG={enabled:true,url:"https://fixture.supabase.co",publishableKey:"sb_publishable_fixture",cloud:true,hosted:true};'))
    page.goto(BASE+"/marketplace-staging.html")
    page.locator(".nav-direct button[data-id=login]").click()
    page.locator("input[name=email]").fill("fixture@example.invalid")
    page.locator("input[name=password]").fill("FixturePassword123!")
    page.locator("form[data-form=login] button").click()
    expect(page.get_by_role("heading",name="Arbeitscockpit 3.11")).to_be_visible()
    page.locator("button[data-action=ops_case]").click()
    page.locator("form[data-form='ops:case_save'] select[name=stage]").select_option("research")
    page.locator("form[data-form='ops:case_save'] input[name=next_action]").fill("Fiktive Recherche")
    page.locator("form[data-form='ops:case_save'] button").click()
    expect(page.locator("form[data-form='ops:case_save'] select[name=stage]")).to_have_value("research")
    page.locator("form[data-form='ops:note_add'] textarea").fill("Fiktive interne Notiz")
    page.locator("form[data-form='ops:note_add'] button").click()
    expect(page.get_by_text("Fiktive interne Notiz",exact=False).first).to_be_visible()
    page.locator("form[data-form='ops:task_add'] input[name=title]").fill("Fiktive Aufgabe")
    page.locator("form[data-form='ops:task_add'] button").click()
    expect(page.get_by_text("Fiktive Aufgabe",exact=True)).to_be_visible()
    # Staff account fixture: only assigned tasks, never owner navigation or contact data.
    staff_task={"task_id":"00000000-0000-4000-8000-000000000003","brief":"Fiktive Recherche","state":"assigned","result":"","feedback":"","due_on":"2026-12-20","candidate_name":"","candidate_website":""}
    def mock_staff(route):
        req=route.request
        if req.method=="OPTIONS":
            route.fulfill(status=204,headers={"access-control-allow-origin":"*","access-control-allow-methods":"POST, OPTIONS","access-control-allow-headers":"apikey, content-type, authorization"})
            return
        data=req.post_data_json
        if "/auth/v1/token" in req.url: result={"access_token":"fixture.token"}
        elif data.get("action")=="team":
            op=data["data"]["op"]
            if op=="identity": result={"owner":False,"staff_role":"researcher"}
            elif op=="my_tasks": result=[staff_task]
            elif op=="submit":
                staff_task.update(state="submitted",result=data["data"]["payload"]["result"])
                result={"ok":True}
            else: raise AssertionError(op)
        else: raise AssertionError(data)
        route.fulfill(status=200,content_type="application/json",body=json.dumps(result),headers={"access-control-allow-origin":"*"})
    page.unroute("https://fixture.supabase.co/**")
    page.route("https://fixture.supabase.co/**",mock_staff)
    page.goto(BASE+"/marketplace-staging.html")
    page.locator(".nav-direct button[data-id=login]").click()
    page.locator("input[name=email]").fill("staff@example.invalid")
    page.locator("input[name=password]").fill("FixturePassword123!")
    page.locator("form[data-form=login] button").click()
    expect(page.get_by_role("heading",name="Meine Aufgaben")).to_be_visible()
    assert page.locator("#nav button[data-id=operations]").count()==0
    page.locator("form[data-form='team:submit'] textarea").fill("Fiktiver Ergebnisbericht")
    page.locator("form[data-form='team:submit'] button").click()
    expect(page.get_by_text("Fiktiver Ergebnisbericht",exact=True)).to_be_visible()
    # Customer portal mock: separate authenticated customer without company profile.
    customer_item={"id":jobid,"title":"Fiktive Kundenanfrage","kind":"request","status":"pending","region":"PLZ 56068","trade":"Elektro","postal_code":"56068","description":"Fiktives Projekt","unread":0}
    customer_messages=[]
    def mock_customer(route):
        req=route.request
        if req.method=="OPTIONS":
            route.fulfill(status=204,headers={"access-control-allow-origin":"*","access-control-allow-methods":"POST, OPTIONS","access-control-allow-headers":"apikey, content-type, authorization"})
            return
        data=req.post_data_json
        if "/auth/v1/token" in req.url: result={"access_token":"fixture.token"}
        elif data.get("action")=="team": result={"owner":False,"staff_role":None}
        elif data.get("action")=="me": result={"owner":False,"company":None,"terms_version":"STAGING-v1"}
        elif data.get("action")=="customer_portal":
            op=data["data"]["op"]
            if op=="profile": result={"email":"customer@example.invalid","display_name":"Testkunde","phone":""}
            elif op=="my_requests": result={"total":1,"page":1,"items":[customer_item]}
            elif op=="request": result={"job":customer_item,"messages":customer_messages}
            elif op=="send":
                customer_messages.append({"body":data["data"]["payload"]["body"],"from_owner":False,"created_at":"2026-12-12T12:00:00Z"})
                result={"ok":True}
            else: raise AssertionError(op)
        else: raise AssertionError(data)
        route.fulfill(status=200,content_type="application/json",body=json.dumps(result),headers={"access-control-allow-origin":"*"})
    page.unroute("https://fixture.supabase.co/**")
    page.route("https://fixture.supabase.co/**",mock_customer)
    page.goto(BASE+"/marketplace-staging.html")
    page.locator(".nav-direct button[data-id=login]").click()
    page.locator("input[name=email]").fill("customer@example.invalid")
    page.locator("input[name=password]").fill("FixturePassword123!")
    page.locator("form[data-form=login] button").click()
    expect(page.get_by_role("heading",name="Meine Anfragen")).to_be_visible()
    expect(page.get_by_text("Fiktive Kundenanfrage",exact=True)).to_be_visible()
    page.locator("button[data-action=customer_open]").click()
    page.locator("form[data-form='customer:send'] textarea").fill("Fiktive Kundenrückfrage")
    page.locator("form[data-form='customer:send'] button").click()
    expect(page.get_by_text("Fiktive Kundenrückfrage",exact=True)).to_be_visible()
    # Guest test code and status flow (mocked network, no real data).
    guest_calls=[]
    def mock_guest(route):
        req=route.request
        if req.method=="OPTIONS":
            route.fulfill(status=204,headers={"access-control-allow-origin":"*","access-control-allow-methods":"POST, OPTIONS","access-control-allow-headers":"apikey, content-type, authorization"})
            return
        data=req.post_data_json
        assert data.get("action")=="guest_intake",data
        op=data["data"]["op"]; guest_calls.append(op)
        if op=="submit_guest": result={"id":jobid,"guest":True}
        elif op=="guest_status": result={"id":jobid,"status":"pending"}
        else: raise AssertionError(op)
        route.fulfill(status=200,content_type="application/json",body=json.dumps(result),headers={"access-control-allow-origin":"*"})
    page.unroute("https://fixture.supabase.co/**")
    page.route("https://fixture.supabase.co/**",mock_guest)
    page.goto(BASE+"/marketplace-staging.html")
    page.locator(".nav-direct button[data-action=sos_request]").click()
    page.locator("select[name=trade]").select_option("Elektro")
    page.locator("input[name=zip]").fill("56068")
    page.locator("select[name=urgency]").select_option("Heute")
    page.locator("input[name=name]").fill("Fiktiv")
    page.locator("input[name=phone]").fill("0000000")
    page.locator("input[name=email]").fill("guest@example.invalid")
    page.locator("textarea[name=description]").fill("Fiktiver SOS-Auftrag")
    page.locator("input[name=guest_code]").fill("a"*64)
    page.locator("input[name=privacy]").check()
    page.locator("form[data-form=restored_sos] button").click()
    expect(page.get_by_text("Testanfrage gespeichert.",exact=False)).to_be_visible()
    page.locator("#app button[data-page=track]").click()
    page.locator("form[data-form=guest_track] input").fill("a"*64)
    page.locator("form[data-form=guest_track] button").click()
    expect(page.locator("#app [role=status]")).to_be_visible()
    assert guest_calls==["submit_guest","guest_status"],guest_calls
    assert not errors,errors
    browser.close()
    print("Chromium browser: demo workflow, disabled gate, four languages, mocked signup/signin and owner sync passed.")
