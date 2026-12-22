import os,tempfile,threading,server
from pathlib import Path
from playwright.sync_api import sync_playwright
with tempfile.TemporaryDirectory() as td,sync_playwright() as pw:
    server.DATA=Path(td)
    secret=server.bootstrap()
    http=server.ThreadingHTTPServer(('127.0.0.1',server.PORT),server.Handler)
    threading.Thread(target=http.serve_forever,daemon=True).start()
    try:
        browser=pw.chromium.launch()
        for w in [390,1280]:
            p=browser.new_page(viewport=dict(width=w,height=850))
            errors=[]
            p.on('pageerror',lambda e: errors.append(str(e)))
            p.goto(server.ORIGIN)
            p.fill('#key',secret)
            p.press('#key','Enter')
            p.wait_for_selector('nav button',timeout=4000)
            n=p.locator('nav button').count()
            for i in range(n):
                p.locator('nav button').nth(i).click()
                assert p.locator('#view h2').count()
                assert p.evaluate('document.documentElement.scrollWidth <= innerWidth'),p.locator('nav button').nth(i).inner_text()
            assert not errors,errors
            print('OK · Chromium',w,'px ·',n,'Ansichten')
            p.close()
        browser.close()
    finally:http.shutdown();http.server_close()
