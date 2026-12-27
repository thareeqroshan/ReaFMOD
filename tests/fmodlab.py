"""Headless FMOD Studio + Script Server client used for boundary testing."""
import socket, subprocess, time, os, json, pathlib, sys
LAB=pathlib.Path(__file__).resolve().parent
ROOT=r"C:\Program Files\FMOD SoundSystem\FMOD Studio "
def listening(port=3663, host='127.0.0.1', t=0.3):
    try:
        with socket.create_connection((host,port),t): return True
    except OSError: return False
def children():
    """[(pid, parent pid, exe name)] of everything that runs"""
    import ctypes as C, ctypes.wintypes as W
    k=C.WinDLL('kernel32'); k.CreateToolhelp32Snapshot.restype=W.HANDLE
    class E(C.Structure): _fields_=[('size',W.DWORD),('u',W.DWORD),('pid',W.DWORD),('heap',C.c_size_t),('mod',W.DWORD),('threads',W.DWORD),('parent',W.DWORD),('pri',C.c_long),('flags',W.DWORD),('exe',W.WCHAR*260)]
    h=W.HANDLE(k.CreateToolhelp32Snapshot(2,0)); e=E(C.sizeof(E)); out=[]; go=k.Process32FirstW(h,C.byref(e))
    while go: out.append((e.pid,e.parent,e.exe)); go=k.Process32NextW(h,C.byref(e))
    k.CloseHandle(h); return out
def no_crash_reports(pid):
    """FMOD uploads crash reports by itself. A test must not send anything, so its crash handler is stopped."""
    for p,parent,exe in children():
        if parent==pid and 'crashpad' in exe.lower(): subprocess.run(['taskkill','/F','/PID',str(p)],capture_output=True)
def launch(version, project=None, port_wait=60, extra=()):
    exe=ROOT+version+r"\FMOD Studio.exe"
    log=LAB/'out'/('log-'+version); log.mkdir(parents=True,exist_ok=True)
    args=[exe,'-platform','minimal','-log-dir',str(log),*extra]
    if project: args.append(str(project))
    si=subprocess.STARTUPINFO(); si.dwFlags|=subprocess.STARTF_USESHOWWINDOW; si.wShowWindow=0
    p=subprocess.Popen(args,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,startupinfo=si)
    t0=time.time()
    while time.time()-t0<port_wait:
        if p.poll() is not None: return p,None
        no_crash_reports(p.pid)
        if owner_ok(p.pid): no_crash_reports(p.pid); return p,time.time()-t0
        time.sleep(.25)
    return p,None
def owner_ok(pid):
    r=subprocess.run(['netstat','-ano','-p','TCP'],capture_output=True,text=True).stdout
    r+=subprocess.run(['netstat','-ano','-p','TCPv6'],capture_output=True,text=True).stdout
    return any(':3663 ' in l and 'LISTENING' in l and l.split()[-1]==str(pid) for l in r.splitlines())
def listeners():
    r=subprocess.run(['netstat','-ano'],capture_output=True,text=True).stdout
    return [l.strip() for l in r.splitlines() if ':3663 ' in l and 'LISTENING' in l]
class Client:
    def __init__(s,port=3663,timeout=10,host='127.0.0.1'):
        s.s=socket.create_connection((host,port),timeout); s.s.settimeout(timeout); s.buf=b''; s.n=0
    def send(s,data):
        s.s.sendall(data if isinstance(data,bytes) else data.encode('utf-8'))
    def drain(s,quiet=.4,maxt=10):
        out=b'';t0=time.time(); s.s.settimeout(quiet)
        while time.time()-t0<maxt:
            try: d=s.s.recv(1<<16)
            except (TimeoutError,socket.timeout): break
            except OSError as e: out+=b'<'+str(e).encode()+b'>'; break
            if not d: out+=b'<EOF>'; break
            out+=d
        return out
    def until(s,tok,timeout=30):
        tok=tok if isinstance(tok,bytes) else tok.encode(); t0=time.time(); s.s.settimeout(.25)
        while tok not in s.buf:
            if time.time()-t0>timeout: raise TimeoutError(repr(s.buf[-300:]))
            try: d=s.s.recv(1<<20)
            except (TimeoutError,socket.timeout): continue
            if not d: raise EOFError(repr(s.buf[-300:]))
            s.buf+=d
        i=s.buf.index(tok)+len(tok); r,s.buf=s.buf[:i],s.buf[i:]
        return r
    def call(s,body,timeout=30):
        """body = JS function body returning a JSON-able value"""
        s.n+=1; b,e='<<%d:'%s.n,':%d>>'%s.n
        js='(function(){var r;try{r={ok:true,v:(function(){'+body+'})()};}catch(x){r={ok:false,e:String(x),line:x&&x.lineNumber};}return "<<"+"%d:"+JSON.stringify(r)+":%d"+">>";})()'%(s.n,s.n)
        s.send(js); raw=s.until(e,timeout).decode('utf-8','replace')
        r=json.loads(raw[raw.index(b)+len(b):-len(e)])
        if not r['ok']: raise RuntimeError(r['e'])
        return r.get('v')
    def close(s):
        try: s.s.close()
        except OSError: pass
import shutil, wave, struct, math, array
def fresh(version,name):
    d=LAB/'fmod'/version/name
    if d.exists(): shutil.rmtree(d)
    shutil.copytree(LAB/'tpl'/version,d); return d/'Lab.fspro'
def wav(path,secs=1.0,sr=48000,ch=1,freq=440,width=2):
    path=pathlib.Path(path); path.parent.mkdir(parents=True,exist_ok=True)
    n=int(sr*secs); a=array.array('h',[int(9000*math.sin(2*math.pi*freq*i/sr)) for i in range(min(n,sr))])
    if ch>1: a=array.array('h',[x for x in a for _ in range(ch)])
    raw=a.tobytes(); need=n*ch*2; raw=(raw*(need//max(1,len(raw))+1))[:need]
    w=wave.open(str(path),'wb'); w.setnchannels(ch); w.setsampwidth(2); w.setframerate(sr); w.writeframes(raw); w.close(); return str(path).replace('\\','/')
def tr(c,label,js,to=10):
    try: r=c.call(js,to)
    except TimeoutError as e: r='TIMEOUT '+str(e)[:200]
    except EOFError as e: r='EOF '+str(e)[:200]
    except Exception as e: r='THROWS '+str(e)[:250]
    print('  %-40s %s'%(label,str(r)[:330])); return r
def frames(c,timeout=30):
    """read frames until out()/error(); returns (kind,text,logs)"""
    logs=[]
    while True:
        f=c.until(b'\0',timeout)[:-1].decode('utf-8','replace')
        if not f.strip(): continue   # tail of an earlier reply
        if f.startswith('log(): '): logs.append(f[7:].rstrip()); continue
        if f.startswith('out(): '): return 'out',f[7:].rstrip('\r\n'),logs
        return 'error',f.split('(): ',1)[-1].rstrip('\r\n'),logs
def rpc(c,js,timeout=30):
    c.send(js); k,t,l=frames(c,timeout)
    if k!='out': raise RuntimeError(t)
    return t
def push(c,key,text,size=16000,timeout=120):
    parts=[text[i:i+size] for i in range(0,len(text),size)]
    for i,x in enumerate(parts): rpc(c,'__rf.put(%s,%d,%s)'%(json.dumps(key),i,json.dumps(x,ensure_ascii=True)))
    return len(parts)
def install(c): return rpc(c,(LAB/'bridge.js').read_text(encoding='utf-8'))
