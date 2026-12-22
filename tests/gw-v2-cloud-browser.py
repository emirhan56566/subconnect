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
        expect(page.locator(".nav-direct button[data-id=catalog]")).to_have_text("Auftragsbörse")
        expect(page.locator(".nav-direct button[data-id=login]")).to_have_count(0)
        expect(page.locator("#gw-navlinks button[data-id=login]")).not_to_be_visible()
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
        # The public inquiry route may now be open. Never submit to live cloud.
        expect(page.locator("input[name=name]")).to_be_editable()
        expect(page.locator("input[name=email]")).to_be_editable()
        expect(page.locator("input[name=phone]")).to_be_editable()
        page.locator("#nav button.brand").click()
        page.locator(".tradechoice[data-trade='Rohbau']").click()
        expect(page.locator("select[name=trade]")).to_have_value("Rohbau")
        page.locator("#nav button.brand").click()
        page.locator(".home-sos button").click()
        expect(page.locator("form[data-form=restored_sos] input[name=phone]")).to_be_visible()
        expect(page.locator("form[data-form=restored_sos] input[name=deadline]")).to_be_visible()
        page.locator("#nav button.brand").click()
        expect(page.locator(".home-hero h1")).to_be_visible()
        expect(page.locator("#notice")).not_to_have_text("Laden …")
        with page.expect_response(lambda r:"oyyvkppkqtermfzqbbeb.supabase.co/functions/v1/gw-v2" in r.url and r.request.method=="POST" and r.request.post_data_json.get("action")=="catalog") as resp:
            page.locator(".nav-direct button[data-id=catalog]").click()
        assert resp.value.status==200,resp.value.status
        catalog=resp.value.json()
        assert len(catalog['items'])==50 and catalog['locked']==0 and catalog['access']=='free'
        assert catalog['total']>50 and catalog['page']==1
        expect(page.get_by_text("Alle verfügbaren öffentlichen Ausschreibungen und Originallinks kostenlos, ohne Abo und ohne Anmeldung.")).to_be_visible()
        assert page.locator("a[target=_blank][href^='https://']").count()>0
        with page.expect_response(lambda r:"oyyvkppkqtermfzqbbeb.supabase.co/functions/v1/gw-v2" in r.url and r.request.method=="POST" and r.request.post_data_json.get("action")=="catalog") as next_resp:
            page.locator('button[data-action=catalog_page][data-id="2"]').click()
        p2=next_resp.value.json()
        assert p2['page']==2 and p2['locked']==0 and len(p2['items'])==50
        assert not {j['id'] for j in catalog['items']} & {j['id'] for j in p2['items']}
        expect(page.locator('button[data-action=catalog_page][data-id="1"]')).to_be_visible()
        expect(page.locator("#notice")).not_to_have_text("Laden …")
        expect(page.get_by_role("heading",name="Öffentliche Aufträge")).to_be_visible()
        page.locator("#gw-menu").click()
        page.locator("#lang").select_option("en")
        expect(page.get_by_role("heading",name="Public tenders")).to_be_visible()
        page.locator("#gw-menu").click()
        page.locator(".nav-group summary").filter(has_text="Marketplace").click()
        expect(page.locator(".nav-sub button[data-id=plans]")).to_have_count(0)
        expect(page.get_by_text("All available public tenders and original links are free, without a subscription or sign-in.")).to_be_visible()
        page.locator("#nav button.brand").click()
        expect(page.locator(".tradechoice")).to_have_count(18)
        page.locator("#gw-menu").click()
        page.locator("#gw-navlinks button[data-id=login]").click()
        page.get_by_role("button",name="Forgot password",exact=True).click()
        expect(page.get_by_role("heading",name="Forgot password")).to_be_visible()
        assert not errors,errors
        browser.close()
        print("Restored homepage, 18 trade tiles, local four-step draft, SOS fields, cloud catalog, language and free catalog pagination tested.")
finally:
    proc.terminate()
    proc.wait(timeout=10)
