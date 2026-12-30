"""Run REAPER with an isolated config on a hidden Windows desktop."""
import ctypes as C, ctypes.wintypes as W, pathlib, time, os
LAB=pathlib.Path(__file__).resolve().parent
EXE=r"C:\Program Files\REAPER (x64)\reaper.exe"
u=C.WinDLL('user32',use_last_error=True); k=C.WinDLL('kernel32',use_last_error=True)
u.CreateDesktopW.restype=W.HANDLE; u.CreateDesktopW.argtypes=[W.LPCWSTR,W.LPCWSTR,C.c_void_p,W.DWORD,W.DWORD,C.c_void_p]
class SI(C.Structure): _fields_=[('cb',W.DWORD),('r',W.LPWSTR),('desk',W.LPWSTR),('title',W.LPWSTR),('x',W.DWORD),('y',W.DWORD),('xs',W.DWORD),('ys',W.DWORD),('xc',W.DWORD),('yc',W.DWORD),('fa',W.DWORD),('flags',W.DWORD),('show',W.WORD),('cbr2',W.WORD),('r2',C.c_void_p),('i',W.HANDLE),('o',W.HANDLE),('e',W.HANDLE)]
class PI(C.Structure): _fields_=[('p',W.HANDLE),('t',W.HANDLE),('pid',W.DWORD),('tid',W.DWORD)]
_desk=None; HIDDEN=bool(os.environ.get('HIDDEN'))
def desk():
    global _desk
    if not _desk:
        _desk=u.CreateDesktopW('reafmodlab',None,None,0,0x10000000,None)
        if not _desk: raise C.WinError(C.get_last_error())
    return _desk
if HIDDEN: # HIDDEN=1: window tests run on the hidden desktop too and disturb nobody. Pictures stay empty there, and there is no mouse
    u.SetThreadDesktop.argtypes=[W.HANDLE]
    if not u.SetThreadDesktop(desk()): raise C.WinError(C.get_last_error())
class Reaper:
    def __init__(s,*args,cfg=LAB/'reaper/cfg/reaper.ini',visible=False):
        si=SI(); si.cb=C.sizeof(SI); pi=PI()
        if visible and not HIDDEN: si.flags,si.show=1,7 # on the real desktop, minimised and without taking focus: only there can the window be drawn
        else: desk(); si.desk='WinSta0\\reafmodlab'
        cmd='"%s" -cfgfile "%s" -newinst -nosplash -ignoreerrors %s'%(EXE,cfg,' '.join('"%s"'%a for a in args))
        if not k.CreateProcessW(None,C.create_unicode_buffer(cmd),None,None,False,0,None,None,C.byref(si),C.byref(pi)): raise C.WinError(C.get_last_error())
        s.h,s.pid=pi.p,pi.pid
    def running(s): return k.WaitForSingleObject(s.h,0)==0x102
    def kill(s):
        import subprocess; subprocess.run(['taskkill','/F','/T','/PID',str(s.pid)],capture_output=True); k.WaitForSingleObject(s.h,5000)
    def windows(s):
        out=[]; T=C.WINFUNCTYPE(W.BOOL,W.HWND,W.LPARAM)
        def txt(h):
            b=C.create_unicode_buffer(2000); r=C.c_size_t(); u.SendMessageTimeoutW(h,13,2000,b,2,500,C.byref(r)); return b.value
        def cb(h,_):
            p=W.DWORD(); u.GetWindowThreadProcessId(h,C.byref(p))
            if p.value==s.pid and u.IsWindowVisible(h):
                b=C.create_unicode_buffer(80); u.GetClassNameW(h,b,80); kids=[]
                if b.value=='#32770': u.EnumChildWindows(h,T(lambda x,_:(kids.append(txt(x)),True)[1]),0)
                out.append((b.value,txt(h),[x for x in kids if x][:8]))
            return True
        u.EnumDesktopWindows(desk(),T(cb),0); return out
    def titles(s):
        out=[]; T=C.WINFUNCTYPE(W.BOOL,W.HWND,W.LPARAM)
        def cb(h,_):
            p=W.DWORD(); u.GetWindowThreadProcessId(h,C.byref(p)); b=C.create_unicode_buffer(300); u.GetWindowTextW(h,b,300); r=W.RECT(); u.GetWindowRect(h,C.byref(r))
            if p.value==s.pid and u.IsWindowVisible(h): out.append((b.value,r.left,r.top,r.right-r.left,r.bottom-r.top))
            return True
        u.EnumWindows(T(cb),0); return out
    def wait_file(s,path,timeout=30):
        t=time.time(); path=pathlib.Path(path)
        while time.time()-t<timeout:
            if path.exists() and path.stat().st_size: time.sleep(.1); return path.read_text(encoding='utf-8',errors='replace')
            if not s.running(): return 'REAPER exited early'
            time.sleep(.1)
        return 'TIMEOUT windows=%r'%s.windows()
def press_keys(h,what):
    """Key presses for one window only, also when it is not the active one. what: texts, and numbers for keys such as 0x0D (Enter)."""
    for x in what:
        if isinstance(x,str):
            for c in x: u.PostMessageW(h,0x102,ord(c),1); time.sleep(.04)
        else: sc=u.MapVirtualKeyW(x,0); u.PostMessageW(h,0x100,x,1|sc<<16); time.sleep(.08); u.PostMessageW(h,0x101,x,1|sc<<16|3<<30); time.sleep(.15)
    time.sleep(.3)
def capture(pid,title,path,any_title=False,crop=None,window=None):
    """Picture of a window, also when it is off-screen. Needs the real desktop."""
    import struct, zlib
    g=C.WinDLL('gdi32'); found=[]; T=C.WINFUNCTYPE(W.BOOL,W.HWND,W.LPARAM)
    def cb(h,_):
        p=W.DWORD(); u.GetWindowThreadProcessId(h,C.byref(p)); b=C.create_unicode_buffer(300); u.GetWindowTextW(h,b,300)
        if p.value==pid and u.IsWindowVisible(h) and (any_title in b.value if isinstance(any_title,str) else b.value!='' if any_title else b.value.startswith(title) if title else b.value==''): found.append(h)
        return True
    found.append(window) if window else u.EnumWindows(T(cb),0)
    if not found: return None
    h=found[0]; r=W.RECT(); u.GetClientRect(h,C.byref(r)); w,t=r.right,r.bottom
    u.GetDC.restype=g.CreateCompatibleDC.restype=g.CreateCompatibleBitmap.restype=g.SelectObject.restype=C.c_void_p
    dc=C.c_void_p(u.GetDC(None)); m=C.c_void_p(g.CreateCompatibleDC(dc)); bm=C.c_void_p(g.CreateCompatibleBitmap(dc,w,t)); g.SelectObject(m,bm); u.PrintWindow(h,m,3)
    class BI(C.Structure): _fields_=[('s',W.DWORD),('w',W.LONG),('h',W.LONG),('p',W.WORD),('b',W.WORD),('c',W.DWORD),('i',W.DWORD),('x',W.LONG),('y',W.LONG),('u',W.DWORD),('m',W.DWORD)]
    bi=BI(40,w,-t,1,32,0,0,0,0,0,0); buf=C.create_string_buffer(w*t*4); g.GetDIBits(m,bm,0,t,buf,C.byref(bi),0); g.DeleteObject(bm); g.DeleteDC(m); u.ReleaseDC(None,dc)
    b=buf.raw
    if crop: x0,y0,x1,y1=crop(h); b=b''.join(b[(y*w+x0)*4:(y*w+x1)*4] for y in range(y0,min(y1,t))); w,t=x1-x0,min(y1,t)-y0
    px=bytearray(w*t*3); px[0::3],px[1::3],px[2::3]=b[2::4],b[1::4],b[0::4]
    part=lambda n,x: struct.pack('>I',len(x))+n+x+struct.pack('>I',zlib.crc32(n+x))
    pathlib.Path(path).write_bytes(b'\x89PNG\r\n\x1a\n'+part(b'IHDR',struct.pack('>IIBBBBB',w,t,8,2,0,0,0))+part(b'IDAT',zlib.compress(b''.join(b'\0'+px[i*w*3:(i+1)*w*3] for i in range(t))))+part(b'IEND',b'')); return w,t
def picture(R,path,w=1100,h=520):
    """REAPER's tracks and timeline without the rest of its window."""
    T=C.WINFUNCTYPE(W.BOOL,W.HWND,W.LPARAM); main=[]
    def cb(x,_):
        p=W.DWORD(); u.GetWindowThreadProcessId(x,C.byref(p)); b=C.create_unicode_buffer(300); u.GetClassNameW(x,b,300)
        if p.value==R.pid and b.value=='REAPERwnd': main.append(x)
        return True
    u.EnumWindows(T(cb),0); u.ShowWindow(main[0],4); u.SetWindowPos(main[0],1,40,40,w,h,0x10); time.sleep(1.2)
    def crop(m):
        o=W.POINT(0,0); u.ClientToScreen(m,C.byref(o)); r=[]
        def kid(x,_):
            b=C.create_unicode_buffer(100); u.GetClassNameW(x,b,100); q=W.RECT(); u.GetWindowRect(x,C.byref(q))
            if u.IsWindowVisible(x) and b.value in ('REAPERTCPDisplay','REAPERTrackListWindow','REAPERTimeDisplay'): r.append((q.left-o.x,q.top-o.y,q.right-o.x,q.bottom-o.y))
            return True
        for _ in range(40): # right after a project was opened they can still be hidden
            r.clear(); u.EnumChildWindows(m,T(kid),0)
            if len(r)>2: break
            time.sleep(.25)
        return max(0,min(x[0] for x in r)),max(0,min(x[1] for x in r)),max(x[2] for x in r),max(x[3] for x in r)
    time.sleep(.3); return capture(R.pid,'',str(path),crop=crop,window=main[0]) # not by title: the license window has REAPER's name in it too
def idle():
    """Seconds since someone last used the PC. On the hidden desktop nobody is in the way."""
    if HIDDEN: return 1e6
    class L(C.Structure): _fields_=[('s',W.UINT),('t',W.DWORD)]
    x=L(C.sizeof(L)); u.GetLastInputInfo(C.byref(x)); return ((k.GetTickCount()&0xFFFFFFFF)-x.t&0xFFFFFFFF)/1000
class StudioGUI(Reaper):
    """Real (qwindows) FMOD Studio on the hidden desktop."""
    def __init__(s,version,project):
        desk(); si=SI(); si.cb=C.sizeof(SI); si.desk='WinSta0\\reafmodlab'; pi=PI(); log=LAB/'out'/('gui-'+version); log.mkdir(parents=True,exist_ok=True)
        cmd='"C:\\Program Files\\FMOD SoundSystem\\FMOD Studio %s\\FMOD Studio.exe" -log-dir "%s" "%s"'%(version,log,project)
        if not k.CreateProcessW(None,C.create_unicode_buffer(cmd),None,None,False,0,None,None,C.byref(si),C.byref(pi)): raise C.WinError(C.get_last_error())
        s.h,s.pid=pi.p,pi.pid
class StudioWindow(Reaper):
    """FMOD Studio with its real window on the real desktop, behind the other windows and without taking focus, for pictures."""
    def __init__(s,version,project,w=1280,h=760):
        from fmodlab import no_crash_reports, owner_ok
        si=SI(); si.cb=C.sizeof(SI); si.flags,si.show=1,7; si.desk='WinSta0\\reafmodlab' if HIDDEN else None; pi=PI(); log=LAB/'out'/('gui-'+version); log.mkdir(parents=True,exist_ok=True); cwd="C:\\Program Files\\FMOD SoundSystem\\FMOD Studio "+version
        if not k.CreateProcessW(None,C.create_unicode_buffer('"%s\\FMOD Studio.exe" -log-dir "%s" "%s"'%(cwd,log,project)),None,None,False,0,None,None,C.byref(si),C.byref(pi)): raise C.WinError(C.get_last_error())
        s.h,s.pid,s.size=pi.p,pi.pid,(w,h); t=time.time()
        while time.time()-t<60: # it shows its window by itself: move it away as soon as it is there
            no_crash_reports(s.pid); s.park()
            if owner_ok(s.pid): break
            time.sleep(.1)
        no_crash_reports(s.pid); time.sleep(1); s.park()
    def handles(s):
        out=[]; T=C.WINFUNCTYPE(W.BOOL,W.HWND,W.LPARAM)
        def cb(h,_):
            p=W.DWORD(); u.GetWindowThreadProcessId(h,C.byref(p))
            if p.value==s.pid and u.IsWindowVisible(h): out.append(h)
            return True
        u.EnumWindows(T(cb),0); return out
    def park(s):
        for h in s.handles(): u.ShowWindow(h,4); u.SetWindowPos(h,1,40,40,s.size[0],s.size[1],0x10) # behind everything and never active; outside the monitor it would not be painted
