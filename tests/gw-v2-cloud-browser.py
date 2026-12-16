"""Read-only mobile cloud staging UI smoke test. Never sends a customer request."""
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
        expect(page.locator(".home-hero h1")).to_contain_text("Die passenden Fachbetriebe.")
        expect(page.locator(".tradechoice")).to_have_count(18)
        expect(page.locator("#gw-navlinks")).not_to_be_visible()
        expect(page.locator(".nav-direct button[data-action=sos_request]")).to_be_visible()
        page.locator("#gw-menu").click()
        expect(page.locator("#gw-navlinks")).to_be_visible()
        page.locator(".nav-group summary").filter(has_text="Leistungen").click()
        expect(page.locator(".nav-sub button[data-page=services]")).to_be_visible()
        page.locator(".nav-group summary").filter(has_text="Auftragsbörse").click()
        expect(page.locator(".nav-sub button[data-page=services]")).not_to_be_visible()
        expect(page.locator(".nav-sub button[data-id=catalog]")).to_be_visible()
        page.keyboard.press("Escape")
        page.keyboard.press("Escape")
        expect(page.locator("#gw-navlinks")).not_to_be_visible()
        page.locator("#quicktrade").select_option("Elektro")
        page.locator("#quickzip").fill("56068")
        page.locator("#quickstart button").click()
        expect(page.locator("select[name=trade]")).to_have_value("Elektro")
        expect(page.locator("input[name=zip]")).to_have_value("56068")
        page.locator("select[name=customer_type]").select_option("Gewerbeunternehmen")
        page.locator("form[data-form=restored_step] button").last.click()
        page.locator("input[name=title]").fill("Fiktives Projekt")
        page.locator("select[name=start]").select_option("Flexibel")
        page.locator("textarea[name=description]").fill("Fiktive Leistungsbeschreibung")
        page.locator("form[data-form=restored_step] button").last.click()
        expect(page.get_by_text("Ihr Suchprofil ist vorbereitet")).to_be_visible()
        page.locator("form[data-form=restored_step] button").last.click()
        page.locator("input[name=name]").fill("Testfirma")
        page.locator("input[name=email]").fill("demo@example.invalid")
        if page.locator("select[name=public_mode]").count():
            page.locator("select[name=public_mode]").select_option("preview")
        page.locator("input[name=privacy]").check()
        page.locator("form[data-form=restored_step] button").last.click()
        expect(page.get_by_text("Keine Daten wurden übertragen",exact=False)).to_be_visible()
        page.locator("#app button[data-page=home]").click()
        page.locator(".tradechoice[data-trade='Rohbau']").click()
        expect(page.locator("select[name=trade]")).to_have_value("Rohbau")
        page.locator("#nav button.brand").click()
        page.locator(".home-sos button").click()
        expect(page.locator("form[data-form=restored_sos] input[name=phone]")).to_be_visible()
        expect(page.locator("form[data-form=restored_sos] input[name=deadline]")).to_be_visible()
        page.locator("#nav button.brand").click()
        with page.expect_response(lambda r:"oyyvkppkqtermfzqbbeb.supabase.co/functions/v1/gw-v2" in r.url and r.request.method=="POST" and r.request.post_data_json.get("action")=="catalog") as resp:
            page.locator(".market-intro button[data-id=catalog]").click()
        assert resp.value.status==200,resp.value.status
        catalog=resp.value.json()
        assert len(catalog['items'])==10 and catalog['locked']>0 and not catalog['basic']
        expect(page.get_by_role("heading",name="Öffentliche Aufträge")).to_be_visible()
        page.locator("#gw-menu").click()
        page.locator("#lang").select_option("en")
        expect(page.get_by_role("heading",name="Public tenders")).to_be_visible()
        page.locator("#gw-menu").click()
        page.locator(".nav-group summary").filter(has_text="Marketplace").click()
        page.locator(".nav-sub button[data-id=plans]").click()
        expect(page.get_by_text("Subscription payments are disabled in staging.")).to_be_visible()
        page.locator("#nav button.brand").click()
        expect(page.locator(".tradechoice")).to_have_count(18)
        page.locator(".nav-direct button[data-id=login]").click()
        page.get_by_role("button",name="Forgot password",exact=True).click()
        expect(page.get_by_role("heading",name="Forgot password")).to_be_visible()
        assert not errors,errors
        browser.close()
        print("Restored homepage, 18 trade tiles, local four-step draft, SOS fields, cloud catalog, language and Basic tested.")
finally:
    proc.terminate()
    proc.wait(timeout=10)
