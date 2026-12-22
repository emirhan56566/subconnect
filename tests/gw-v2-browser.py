"""Browser smoke/E2E fixtures; never contacts real Supabase or external APIs."""
import json, base64, time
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
        elif "/auth/v1/logout" in req.url or req.url.endswith("/rest/v1/rpc/gw_owner_actions_lock"): result={}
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
    page.get_by_role("button",name="Abmelden",exact=True).click()
    expect(page.get_by_role("button",name="Anmelden",exact=True)).to_be_visible()
    # Owner cockpit contract fixture. This is not a real account or data write.
    jobid="00000000-0000-4000-8000-000000000001"
    fixture_work={"stage":"new","priority":"urgent","next_action":"","followup_on":None}
    fixture_notes=[]
    fixture_tasks=[]
    # Synthetic token only: the app parses exp for its session-refresh logic.
    factor_id="00000000-0000-4000-8000-000000000090"
    challenge_id="00000000-0000-4000-8000-000000000091"
    fixture_token="fixture."+base64.urlsafe_b64encode(json.dumps({"exp":int(time.time())+3600}).encode()).decode().rstrip("=")+".fixture"
    auth_state={"verified":False,"unlocked":False}
    owner_calls=[]
    # A field's selected value changes before the server acknowledges a write.
    # Wait for the specific operations response and the rendered success state;
    # clicking another form while run() is busy intentionally does not submit it.
    def save_erp(op, button):
        with page.expect_response(lambda r: r.request.method=="POST"
                and r.url.endswith("/functions/v1/gw-v2")
                and (r.request.post_data_json or {}).get("action")=="operations"
                and (r.request.post_data_json or {}).get("data",{}).get("op")==op) as saved:
            button.click()
        assert saved.value.status==200 and saved.value.json().get("ok") is True
        expect(page.locator("#gw-action-toast.success")).to_contain_text("Erfolgreich gespeichert")
    unavailable_rpc={
        "gw_erp_case_quick_context","gw_erp_process_read","gw_erp_business_read","gw_erp_management_read",
        "gw_owner_case_dossier","gw_erp_case_data","gw_erp_lv_read","gw_erp_modules","gw_erp_call_read"
    }
    def mock_ops(route):
        req=route.request
        if req.method=="OPTIONS":
            route.fulfill(status=204,headers={"access-control-allow-origin":"*","access-control-allow-methods":"GET, POST, OPTIONS","access-control-allow-headers":"apikey, content-type, authorization"})
            return
        data=req.post_data_json or {}
        if data.get("action")=="pilot_intake_status": result={"enabled":False,"revision":"0","privacy_notice":""}
        elif data.get("action")=="centers": result=[]
        elif data.get("action")=="catalog":
            assert not req.headers.get("authorization"),"Public catalog must not need authentication"
            f=data["data"]; page_no=int(f.get("page",1))
            ids=list(range(1,52)) if not f.get("country") else [51]
            rows=[{"id":str(i),"source":"TED","source_url":"https://ted.europa.eu/en/notice/-/detail/"+str(i)+"-2026","title":"Fiktive Ausschreibung "+str(i),"sector":"construction","region":"DEU","description":"Synthetische Leistungsbeschreibung","deadline":"2027-12-31","cpv_codes":["45000000"]} for i in ids[(page_no-1)*50:page_no*50]]
            result={"items":rows,"total":len(ids),"locked":0,"access":"free","page":page_no,"page_size":50}
        elif "/auth/v1/token" in req.url: result={"access_token":fixture_token}
        elif req.url.endswith("/auth/v1/user"):
            result={"factors":[{"id":factor_id,"status":"verified","factor_type":"totp"}]}
        elif req.url.endswith("/factors/"+factor_id+"/challenge"):
            result={"id":challenge_id}
        elif req.url.endswith("/factors/"+factor_id+"/verify"):
            assert data=={"challenge_id":challenge_id,"code":"123456"}
            auth_state["verified"]=True
            result={"access_token":fixture_token,"refresh_token":"fixture-refresh"}
        elif "/rest/v1/rpc/" in req.url:
            name=req.url.rsplit("/",1)[1]
            owner_calls.append(name)
            if name=="gw_owner_security_status":
                result={"mode":"staging_security","real_approvals_enabled":False,"legacy_enforcement":False,"totp_enrolled":True,"aal2":auth_state["verified"],"fresh_totp":auth_state["verified"],"test_confirmation_count":0}
            elif name=="gw_owner_actions_unlock":
                assert auth_state["verified"]
                auth_state["unlocked"]=True
                result={"unlocked":True}
            else:
                assert auth_state["unlocked"],name
                if name=="gw_owner_session_touch": result={"unlocked":True}
                elif name=="gw_erp_case_worklist":
                    assert data["p_scope"]=="inquiries"
                    result={"total":1,"page":1,"traffic_counts":{"all":1,"active":1},"items":[{"id":jobid,"title":"Fiktiver SOS-Auftrag","kind":"sos","region":"PLZ 56068","customer_name":"Testfirma","status":"pending","stage":fixture_work["stage"],"priority":"urgent","open_tasks":len(fixture_tasks),"due_tasks":0,"disposition":"active","workflow_status":"active","numbers":{"inquiry_number":"AN-2026-000001"},"process":None}]}
                elif name=="gw_erp_case_numbers": result={jobid:{"inquiry_number":"AN-2026-000001"}}
                elif name=="gw_erp_workspace_read":
                    result={"data":[] if data["p_mode"]=="views" else None}
                elif name=="gw_erp_order_docs": result={"draft_only":True,"rows":[]}
                elif name=="gw_erp_candidate_case_read": result={"internal_only":True,"job_id":jobid,"rows":[]}
                elif name=="gw_erp_partner_master_read": result={"internal_only":True,"job_id":jobid,"rows":[],"links":[],"detail":None}
                elif name=="gw_erp_case_file_read": result={"internal_only":True,"job_id":jobid,"pilot_locked":False,"rows":[]}
                elif name=="gw_erp_mail_artifact_read": result={"test_only":True,"external_action":False,"job_id":jobid,"locked":False,"rows":[]}
                elif name=="gw_erp_receipt_mail_read": result={"test_only":True,"enabled":False,"gate":True,"recipient":"receipt-fixture@example.invalid","revision":"0","rows":[]}
                elif name=="gw_erp_task_dependency_read": result={"internal_only":True,"job_id":jobid,"pilot_locked":False,"rows":[]}
                elif name=="gw_erp_project_control_read": result={"internal_only":True,"job_id":jobid,"pilot_locked":False,"rows":[],"total":0,"open":0,"overdue":0}
                elif name=="gw_erp_portal_docs_owner": result={"internal_only":True,"test_only":True,"job_id":jobid,"eligible":False,"shares":[]}
                elif name in unavailable_rpc:
                    # Optional modules are deliberately unavailable in this narrow workflow fixture.
                    route.fulfill(status=403,content_type="application/json",body='{"message":"fixture module unavailable"}',headers={"access-control-allow-origin":"*"})
                    return
                else: raise AssertionError("Unexpected owner RPC: "+name)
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
    # Approved public navigation: marketplace quick action, login only in menu.
    expect(page.locator(".nav-direct button[data-id=catalog]")).to_have_text("Auftragsbörse")
    expect(page.locator(".nav-direct button[data-id=login]")).to_have_count(0)
    expect(page.locator("#gw-navlinks button[data-id=login]")).not_to_be_visible()
    # Approved homepage copy; preserve original slogan and form contract.
    expect(page.locator(".home-hero h1")).to_contain_text("Ihr Projekt.")
    expect(page.locator(".home-hero h1 em")).to_have_text("Die passenden Fachbetriebe.")
    expect(page.locator(".home-hero .eyebrow").first).to_have_text("Persönliche Fachbetriebsvermittlung")
    expect(page.locator(".home-hero > div > p").last).to_contain_text("für Privatpersonen und Unternehmen")
    expect(page.locator(".benefitline span")).to_have_count(5)
    expect(page.locator("#quickstart h2")).to_have_text("Welches Vorhaben möchten Sie umsetzen?")
    expect(page.locator("#quickstart button")).to_have_text("Unverbindliche Projektanfrage starten →")
    expect(page.locator("#quicktrade")).to_be_visible()
    expect(page.locator("#quickzip")).to_be_visible()
    expect(page.locator("#quickstart .muted")).to_contain_text("Testbetrieb")
    # Deterministic guest catalog regression, independent of external source availability.
    page.locator(".nav-direct button[data-id=catalog]").click()
    expect(page.get_by_text("51 Treffer",exact=True)).to_be_visible()
    expect(page.get_by_role("link",name="Originalausschreibung")).to_have_count(50)
    expect(page.locator("button[data-id=plans]")).to_have_count(0)
    page.locator('button[data-action=catalog_page][data-id="2"]').click()
    expect(page.get_by_role("heading",name="Fiktive Ausschreibung 51")).to_be_visible()
    expect(page.get_by_role("link",name="Originalausschreibung")).to_have_count(1)
    expect(page.locator('button[data-action=catalog_page][data-id="3"]')).to_have_count(0)
    page.locator("input[name=country]").fill("DEU")
    page.locator("form[data-form=catalog_search] button").click()
    expect(page.get_by_text("1 Treffer",exact=True)).to_be_visible()
    expect(page.get_by_role("link",name="Originalausschreibung")).to_have_count(1)
    expect(page.locator('button[data-action=catalog_page]')).to_have_count(0)
    page.locator("#nav button.brand").click()
    expect(page.locator(".home-hero h1")).to_be_visible()
    page.locator("#gw-menu").click()
    page.locator("#gw-navlinks button[data-id=login]").click()
    page.locator("input[name=email]").fill("fixture@example.invalid")
    page.locator("input[name=password]").fill("FixturePassword123!")
    page.locator("form[data-form=login] button").click()
    expect(page.get_by_role("heading",name="Anmeldung abschließen")).to_be_visible()
    assert "gw_erp_case_worklist" not in owner_calls
    page.locator("form[data-form=owner_mfa_verify] input[name=code]").fill("123456")
    page.locator("form[data-form=owner_mfa_verify] button").click()
    expect(page.get_by_role("heading",name="Deine Gewerkora-Apps")).to_be_visible()
    assert auth_state["unlocked"]
    page.locator(".erp-app-tile[data-id=cases]").click()
    expect(page.get_by_role("heading",name="Fiktiver SOS-Auftrag")).to_be_visible()
    page.locator("button[data-action=gw_list_open][data-id='"+jobid+"|overview']").first.click()
    expect(page.locator("#gw-order-work-edit")).to_be_visible()
    page.locator("#gw-order-work-edit summary").click()
    page.locator("form[data-form='ops:case_save'] select[name=stage]").select_option("research")
    page.locator("form[data-form='ops:case_save'] input[name=next_action]").fill("Fiktive Recherche")
    save_erp("case_save", page.locator("form[data-form='ops:case_save'] button"))
    assert fixture_work["stage"]=="research" and fixture_work["next_action"]=="Fiktive Recherche"
    expect(page.locator("form[data-form='ops:case_save'] select[name=stage]")).to_have_value("research")
    page.locator(".gw-case-tabs button[data-erp-case-tab=communication]").click()
    expect(page.get_by_role("heading",name="E-Mail-Antworten und Anhänge der Auftragsakte",exact=True)).to_be_visible()
    page.locator("form[data-form='ops:note_add'] textarea").fill("Fiktive interne Notiz")
    save_erp("note_add", page.locator("form[data-form='ops:note_add'] button"))
    assert len(fixture_notes)==1 and fixture_notes[0]["body"]=="Fiktive interne Notiz"
    expect(page.locator("#gw-communication-notes").get_by_text("Fiktive interne Notiz",exact=False)).to_be_visible()
    expect(page.locator("form[data-form='ops:note_add'] textarea")).to_have_value("")
    page.locator(".gw-case-tabs button[data-erp-case-tab=tasks]").click()
    page.locator("#gw-case-task-create input[name=title]").fill("Fiktive Aufgabe")
    save_erp("task_add", page.locator("#gw-case-task-create button"))
    assert len(fixture_tasks)==1 and fixture_tasks[0]["title"]=="Fiktive Aufgabe"
    expect(page.get_by_text("Fiktive Aufgabe",exact=True)).to_be_visible()
    page.locator(".gw-case-tabs button[data-erp-case-tab=communication]").click()
    expect(page.locator("#gw-communication-notes").get_by_text("Fiktive interne Notiz",exact=False)).to_be_visible()
    page.locator(".gw-case-tabs button[data-erp-case-tab=tasks]").click()
    expect(page.get_by_role("heading",name="Aufgabenabhängigkeiten & Reihenfolge",exact=True)).to_be_visible()
    page.locator(".gw-case-tabs button[data-erp-case-tab=budget]").click()
    expect(page.get_by_role("heading",name="Meilensteine, Nachträge & Abweichungen",exact=True)).to_be_visible()
    page.locator(".gw-case-tabs button[data-erp-case-tab=partners]").click()
    expect(page.get_by_role("heading",name="Zentrale Fachbetriebsdatenbank",exact=True)).to_be_visible()
    page.locator(".gw-case-tabs button[data-erp-case-tab=documents]").click()
    expect(page.get_by_role("heading",name="Externe Dokumente & Anhänge (0)")).to_be_visible()
    # Staff account fixture: only assigned tasks, never owner navigation or contact data.
    staff_task={"task_id":"00000000-0000-4000-8000-000000000003","brief":"Fiktive Recherche","state":"assigned","result":"","feedback":"","due_on":"2026-12-20","candidate_name":"","candidate_website":""}
    def mock_staff(route):
        req=route.request
        if req.method=="OPTIONS":
            route.fulfill(status=204,headers={"access-control-allow-origin":"*","access-control-allow-methods":"POST, OPTIONS","access-control-allow-headers":"apikey, content-type, authorization"})
            return
        data=req.post_data_json
        if data.get("action")=="pilot_intake_status": result={"enabled":False,"revision":"0","privacy_notice":""}
        elif "/auth/v1/token" in req.url: result={"access_token":"fixture.token"}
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
    page.locator("#gw-menu").click()
    page.locator("#gw-navlinks button[data-id=login]").click()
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
        if data.get("action")=="pilot_intake_status": result={"enabled":False,"revision":"0","privacy_notice":""}
        elif "/auth/v1/token" in req.url: result={"access_token":"fixture.token"}
        elif data.get("action")=="team": result={"owner":False,"staff_role":None}
        elif data.get("action")=="me": result={"owner":False,"company":None,"terms_version":"STAGING-v1"}
        elif req.url.endswith("/rest/v1/rpc/gw_erp_portal_docs_customer"): result={"test_only":True,"job_id":jobid,"rows":[]}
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
    page.locator("#gw-menu").click()
    page.locator("#gw-navlinks button[data-id=login]").click()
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
        if data.get("action")=="pilot_intake_status":
            result={"enabled":False,"revision":"0","privacy_notice":""}
        else:
            assert data.get("action")=="guest_intake",data
            op=data["data"]["op"]; guest_calls.append(op)
            if op=="submit_guest":
                payload=data["data"]["payload"]
                assert payload["name"]=="TEST-Musterkunde" and payload["email"]=="test@example.invalid" and payload["phone"]=="0000000000"
                result={"id":jobid,"guest":True,"test_only":True,"inquiry_number":"AN-2026-000001"}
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
    page.locator("input[name=name]").fill("TEST-Musterkunde")
    page.locator("input[name=phone]").fill("0000000000")
    page.locator("input[name=email]").fill("test@example.invalid")
    page.locator("textarea[name=description]").fill("Fiktiver SOS-Auftrag")
    page.locator("input[name=guest_code]").fill("a"*64)
    page.locator("input[name=privacy]").check()
    page.get_by_role("button",name="Testanfrage absenden / Vorschau",exact=True).click()
    expect(page.get_by_text("Testanfrage erfolgreich im ERP gespeichert.",exact=False)).to_be_visible()
    page.locator("#app button[data-page=track]").click()
    page.locator("form[data-form=guest_track] input").fill("a"*64)
    page.locator("form[data-form=guest_track] button").click()
    expect(page.locator("#app [role=status]")).to_be_visible()
    assert guest_calls==["submit_guest","guest_status"],guest_calls
    # Direct code-free fictional test with explicitly entered contacts.
    page.locator("#nav button.brand").click()
    page.locator("#quicktrade").select_option("Elektro")
    page.locator("#quickzip").fill("56068")
    page.locator("#quickstart button").click()
    page.locator("select[name=customer_type]").select_option("Privatperson")
    page.locator("form[data-form=restored_step] button").last.click()
    page.locator("input[name=title]").fill("Fiktives Projekt")
    page.locator("select[name=start]").select_option("Flexibel")
    page.locator("textarea[name=description]").fill("Fiktive Beschreibung")
    page.locator("form[data-form=restored_step] button").last.click()
    page.locator("form[data-form=restored_step] button").last.click()
    page.locator("input[name=name]").fill("TEST-Musterkunde")
    page.locator("input[name=email]").fill("test@example.invalid")
    page.locator("input[name=phone]").fill("0000000000")
    page.locator("input[name=privacy]").check()
    page.locator("form[data-form=restored_step] button").last.click()
    expect(page.get_by_text("Testanfrage erfolgreich im ERP gespeichert.",exact=False)).to_be_visible()
    assert guest_calls[-1]=="submit_guest"
    # Real public inquiry form: mock network, no real data or email.
    pilot_calls=[]
    def mock_pilot(route):
        req=route.request
        if req.method=="OPTIONS":
            route.fulfill(status=204,headers={"access-control-allow-origin":"*","access-control-allow-methods":"POST, OPTIONS","access-control-allow-headers":"apikey, content-type, authorization"})
            return
        data=req.post_data_json
        if data.get("action")=="pilot_intake_status":
            result={"enabled":True,"revision":"123","privacy_notice":"Interne Browser-Testsimulation. Keine tatsächliche Übertragung. "*3}
        elif data.get("action")=="pilot_intake_submit":
            pilot_calls.append(data["data"])
            assert data["data"]["name"]=="Individuell eingegebener Name"
            assert data["data"]["email"]=="fixture@example.com"
            assert data["data"]["phone"]=="01234567890"
            assert data["data"]["privacy_ack"] is True
            assert data["data"]["release_revision"]=="123"
            result={"id":jobid,"guest":True,"pilot":True,"inquiry_number":"AN-2026-000001","receipt_state":"accepted"}
        else: raise AssertionError(data)
        route.fulfill(status=200,content_type="application/json",body=json.dumps(result),headers={"access-control-allow-origin":"*"})
    page.unroute("https://fixture.supabase.co/**")
    page.route("https://fixture.supabase.co/**",mock_pilot)
    page.goto(BASE+"/marketplace-staging.html")
    page.locator("#quicktrade").select_option("Elektro")
    page.locator("#quickzip").fill("56068")
    page.locator("#quickstart button").click()
    page.locator("select[name=customer_type]").select_option("Privatperson")
    page.locator("form[data-form=restored_step] button").last.click()
    page.locator("input[name=title]").fill("Eigenes Vorhaben")
    page.locator("select[name=start]").select_option("Flexibel")
    page.locator("textarea[name=description]").fill("Fiktive Beschreibung")
    page.locator("form[data-form=restored_step] button").last.click()
    page.locator("form[data-form=restored_step] button").last.click()
    for field in ("name","email","phone"):
        expect(page.locator("input[name="+field+"]")).to_be_editable()
        expect(page.locator("input[name="+field+"]")).to_have_value("")
    expect(page.locator("input[name=guest_code]")).to_have_count(0)
    expect(page.locator("select[name=public_mode]")).to_have_count(0)
    page.locator("input[name=name]").fill("Individuell eingegebener Name")
    page.locator("input[name=email]").fill("fixture@example.com")
    page.locator("input[name=phone]").fill("01234567890")
    page.locator("input[name=privacy]").check()
    page.get_by_role("button",name="Anfrage unverbindlich absenden",exact=True).click()
    expect(page.get_by_text("Ihre unverbindliche Anfrage wurde gespeichert.",exact=False)).to_be_visible()
    expect(page.get_by_text("AN-2026-000001",exact=True)).to_be_visible()
    assert len(pilot_calls)==1
    expect(page.locator('#issued-guest-code')).to_have_value(pilot_calls[0]['code'])
    page.goto(BASE+'/marketplace-staging.html?fixture=track#track')
    expect(page.locator('form[data-form=guest_track] input[name=code]')).to_be_visible()
    assert not errors,errors
    browser.close()
    print("Chromium browser: demo workflow, disabled gate, four languages, mocked signup/signin and owner sync passed.")
