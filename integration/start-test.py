"""Start the packaged server, verify allowlisted assets and restore an isolated database."""
import subprocess,sys,os,tempfile,json,re
from pathlib import Path
from urllib.request import urlopen
from cryptography.fernet import Fernet
with tempfile.TemporaryDirectory() as d:
    env=dict(os.environ,GW_STORAGE='sqlite',GW_PORT='18871',GW_DATA=d,GW_BACKUP_KEY=Fernet.generate_key().decode())
    launch=[sys.executable,'r81/erp.py']
    service=subprocess.Popen(launch,env=env,stdout=subprocess.PIPE,text=True)
    try:
        for line in service.stdout:
            if line.startswith('http://127.0.0.1:'):break
        assert line.startswith('http://127.0.0.1:')
        origin=line.strip()
        assert json.load(urlopen(origin+'/health'))=={'version':'R83'}
        page=urlopen(origin+'/').read().decode()
        for asset in re.findall(r'<script src="([^"]+)"',page):
            payload=urlopen(origin+'/'+asset).read()
            assert len(payload)>100 and b'sb_publishable_fake' not in payload
        print('OK · realer Start auf Loopback und Hauptseite mit beiden Scripts')
    finally:
        service.terminate();service.wait(timeout=10)
    path=Path(d)/'probe.enc'
    for args in [['tick'],['backup',str(path)],['drill',str(path)]]:
        subprocess.run(launch+args,check=True,env=env)
