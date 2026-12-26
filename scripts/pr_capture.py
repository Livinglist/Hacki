import json, os, re, subprocess as sp, time, traceback
from pathlib import Path
from http.server import HTTPServer, BaseHTTPRequestHandler

out = Path('build/ios-screens').resolve()
out.mkdir(parents=True, exist_ok=True)
app = Path('build/ios/iphonesimulator/Runner.app').resolve()
bundle = 'com.jiaqi.hacki'
def cmd(*args, timeout=400, check=True):
    print('>', *args)
    r = sp.run(list(map(str,args)), text=True, stdout=sp.PIPE, timeout=timeout, check=check)
    if r.stdout and len(r.stdout)<1500: print(r.stdout.strip())
    return r.stdout.strip()
def sim(*args, **kw):
    return cmd('xcrun','simctl',*args, **kw)
def axe(*args, **kw):
    return cmd('axe', *args, '--udid', udid, **kw)
def screen(name):
    time.sleep(1)
    png = folder / (name+'.png')
    for attempt in range(2):
        try:
            axe('screenshot','--output',png,timeout=60)
            break
        except (sp.CalledProcessError, sp.TimeoutExpired):
            time.sleep(3)
    else:
        # simctl requires an explicit display on Duo.
        display = 1 if name in ('folded','startup') else 3
        args = [f'--display={display}'] if kind=='duo' else []
        sim('io', udid, 'screenshot', *args, png)
    print(name, png.stat().st_size)
def pose(p):
    # AXe can time out while iOS is already resizing. The app reports the
    # actual window size and Split View state after each pose change.
    if p=='open': axe('hinge','set','open',check=False)
    if p=='rotate': axe('rotate','left',check=False)
    if p=='portrait': axe('rotate','right',check=False)
    if p=='side':
        axe('split-view', 'left',check=False)
        time.sleep(4)
        axe('split-view','status',check=False)
    time.sleep(2)
    axe('displays', check=False)

class Host(BaseHTTPRequestHandler):
    def respond(self,ok=True):
        self.send_response(200 if ok else 500)
        self.send_header('Content-Type','application/json')
        self.end_headers()
        self.wfile.write(json.dumps(dict(ok=ok,device=kind)).encode())
    def do_GET(self):
        self.respond()
    def do_POST(self):
        global done
        try:
            if self.headers.get('Transfer-Encoding','').lower()=='chunked':
                chunks=[]
                while True:
                    n=int(self.rfile.readline().strip(),16)
                    if n==0: break
                    chunks.append(self.rfile.read(n))
                    self.rfile.readline()
                body=b''.join(chunks)
            else:
                body=self.rfile.read(int(self.headers['Content-Length']))
            data=json.loads(body)
            print(self.path,data)
            if self.path=='/capture':
                name=data['name']
                assert re.fullmatch('[a-z0-9-]+',name)
                (folder/(name+'.json')).write_text(json.dumps(data,indent=2))
                screen(name)
                if data.get('nextPose'): pose(data['nextPose'])
            elif self.path in ('/error','/done'):
                done=True
                if self.path=='/error': screen('error')
            self.respond()
        except Exception:
            traceback.print_exc()
            self.respond(False)
server=HTTPServer(('127.0.0.1',8765),Host)
server.timeout=2
runtimes=json.loads(sim('list','runtimes','-j'))['runtimes']
devices=[('iPhone-Duo','duo'),('iPhone-18-Pro','phone'),('iPhone-18-Pro-Max','phone'),('iPad-mini-A20-Pro','ipad'),('iPad-A16','ipad')]
for model,kind in devices:
    if model!=os.environ['MODEL']: continue
    folder=out/model
    folder.mkdir(exist_ok=True)
    udid=None
    done=False
    try:
        device_type='com.apple.CoreSimulator.SimDeviceType.'+model
        choices=[r for r in runtimes if r['isAvailable'] and r['identifier'].startswith('com.apple.CoreSimulator.SimRuntime.iOS-27') and any(d['identifier']==device_type for d in r.get('supportedDeviceTypes',[]))]
        runtime=max(choices,key=lambda r:r['version'])['identifier']
        udid=sim('create','Hacki-'+model,device_type,runtime)
        print(model,runtime,udid)
        sim('bootstatus',udid,'-b',timeout=600)
        time.sleep(6)
        sim('install',udid,app,timeout=500)
        if kind=='duo':
            axe('hinge','set','closed',check=False)
            time.sleep(3)
        axe('displays',check=False)
        sim('launch','--stdout='+str(folder/'app.log'),'--stderr='+str(folder/'err.log'),udid,bundle)
        start=time.monotonic()
        while not done and time.monotonic()-start<900:
            server.handle_request()
            if time.monotonic()-start>170 and not list(folder.glob('*.png')):
                screen('startup')
                for f in folder.glob('*.log'):
                    print(f.name,f.read_text(errors='replace')[-1300:])
        if not done: screen('timeout')
        for f in folder.glob('*.log'):
            print(f.name,f.read_text(errors='replace')[-950:])
    except Exception:
        traceback.print_exc()
        raise
    finally:
        if udid:
            try:
                sim('shutdown',udid,timeout=180,check=False)
            except sp.TimeoutExpired:
                print('Simulator shutdown still pending')
    expected = {'duo': ['folded','unfolded','rotated','side'], 'ipad': ['portrait','landscape'], 'phone': ['feed','thread']}
    for name in expected[kind]:
        info=json.loads((folder/(name+'.json')).read_text())
        assert (folder/(name+'.png')).stat().st_size>0
        if kind=='duo':
            sizes={'folded': (466,678), 'unfolded': (951,669), 'rotated': (669,951), 'side': (469,669)}
            assert (info['logicalWidth'],info['logicalHeight'])==sizes[name], info
        else:
            assert info['splitView']==(kind=='ipad'), info
server.server_close()
