"""Read-only live cloud staging UI smoke test. No credentials or signup."""
import subprocess, sys, time, urllib.request
from playwright.sync_api import sync_playwright, expect
proc=subprocess.Popen([sys.executable,"start-gewerkora-staging.py","--read-only","--no-browser"],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
try:
    for _ in range(30):
        try:
            urllib.request.urlopen("http://127.0.0.1:8765/",timeout=1).close()
            break
        except OSError:
            time.sleep(.2)
    with sync_playwright() as p:
        browser=p.chromium.launch(headless=True)
        page=browser.new_page(viewport={"width":390,"height":844})
        errors=[]
        page.on("pageerror",lambda e: errors.append(str(e)))
        page.goto("http://127.0.0.1:8765/marketplace-staging.html")
        expect(page.get_by_role("heading",name="Aufträge finden. Unternehmen verbinden.")).to_be_visible()
        with page.expect_response(lambda r:"oyyvkppkqtermfzqbbeb.supabase.co/functions/v1/gw-v2" in r.url and r.request.method=="POST" and r.request.post_data_json.get("action")=="catalog") as resp:
            page.get_by_role("button",name="Öffentliche Aufträge",exact=True).first.click()
        assert resp.value.status==200,resp.value.status
        catalog=resp.value.json()
        assert len(catalog['items'])==10 and catalog['locked']>0 and not catalog['basic'],catalog.keys()
        expect(page.get_by_role("heading",name="Öffentliche Aufträge")).to_be_visible()
        expect(page.get_by_text("Isolierte Cloud-Testumgebung.",exact=False).first).to_be_visible()
        assert page.locator("a[href*='index.html']").count()==0
        assert page.locator("a[href*='admin.html']").count()==0
        page.locator("#lang").select_option("en")
        expect(page.get_by_role("heading",name="Public tenders")).to_be_visible()
        expect(page.get_by_text("More locked tenders",exact=False)).to_be_visible()
        page.get_by_role("button",name="Basic subscription",exact=True).first.click()
        expect(page.get_by_text("Subscription payments are disabled in staging.")).to_be_visible()
        page.get_by_role("button",name="Home",exact=True).first.click()
        expect(page.get_by_role("heading",name="Find tenders. Connect businesses.")).to_be_visible()
        page.get_by_role("button",name="Sign in",exact=True).first.click()
        page.get_by_role("button",name="Forgot password",exact=True).click()
        expect(page.get_by_role("heading",name="Forgot password")).to_be_visible()
        assert not errors,errors
        browser.close()
        print("Actual cloud staging website: localhost launcher -> hosted Edge API HTTP 200; no credentials; mobile layout and language switch passed.")
finally:
    proc.terminate()
    proc.wait(timeout=10)
