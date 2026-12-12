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
    page.get_by_role("button",name="Abmelden",exact=True).click()
    expect(page.get_by_role("button",name="Anmelden",exact=True)).to_be_visible()
    assert not errors,errors
    browser.close()
    print("Chromium browser: demo workflow, disabled gate, four languages, mocked signup/signin and owner sync passed.")
