#!/usr/bin/env python3
"""Local-only frontend for the actual Gewerkora cloud staging database.
No private key, no production form, no remote web server. Python 3 standard library.
"""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from getpass import getpass
import json
import re
import webbrowser
import sys
ROOT = Path(__file__).resolve().parent
PROJECT = "https://oyyvkppkqtermfzqbbeb.supabase.co"
ORIGIN = "http://127.0.0.1:8765"
FILES = {
    "/": ("marketplace-staging.html","text/html; charset=utf-8"),
    "/marketplace-staging.html": ("marketplace-staging.html","text/html; charset=utf-8"),
    "/marketplace-staging.js": ("marketplace-staging.js","application/javascript; charset=utf-8"),
    "/admin-users.js": ("admin-users.js","application/javascript; charset=utf-8"),
}
print("Gewerkora – isolierter Cloud-Testbetrieb")
print("Publishable Key: https://supabase.com/dashboard/project/oyyvkppkqtermfzqbbeb/settings/api-keys")
print("Nur sb_publishable_... eingeben, niemals Secret/Service-Role-Key.")
key = "" if "--read-only" in sys.argv else getpass("Publishable Key (nur im Arbeitsspeicher): ").strip()
if key and not re.fullmatch(r"sb_publishable_[A-Za-z0-9_-]+",key):
    raise SystemExit("Ungueltiger Publishable Key.")
CONFIG = json.dumps({"enabled":True,"url":PROJECT,"publishableKey":key,"cloud":True})
class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.headers.get("Host")!="127.0.0.1:8765":
            self.send_error(403)
            return
        path = self.path.split("?",1)[0]
        if path == "/marketplace-staging-config.js":
            content = ("window.GW_V2_CONFIG=Object.freeze("+CONFIG+");").encode()
            mime = "application/javascript; charset=utf-8"
        elif path in FILES:
            name,mime=FILES[path]
            content=(ROOT/name).read_bytes()
        else:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type",mime)
        self.send_header("Content-Length",str(len(content)))
        self.send_header("Cache-Control","no-store")
        self.send_header("X-Content-Type-Options","nosniff")
        self.send_header("Referrer-Policy","no-referrer")
        self.send_header("Content-Security-Policy","default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; connect-src "+PROJECT+"; img-src 'self' data:; base-uri 'none'; frame-ancestors 'none'; form-action 'none'")
        self.end_headers()
        self.wfile.write(content)
    def log_message(self, fmt,*args):
        pass
with ThreadingHTTPServer(("127.0.0.1",8765),Handler) as server:
    print("Testwebsite: "+ORIGIN+"/marketplace-staging.html")
    print("Beenden: Strg+C. Keine Schluessel werden gespeichert.")
    if "--no-browser" not in sys.argv:
        webbrowser.open(ORIGIN+"/marketplace-staging.html")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
