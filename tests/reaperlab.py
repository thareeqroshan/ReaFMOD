"""Run REAPER with an isolated config on a hidden Windows desktop."""
import ctypes as C, ctypes.wintypes as W, pathlib, time, os
LAB=pathlib.Path(__file__).resolve().parent
EXE=r"C:\Program Files\REAPER (x64)\reaper.exe"
u=C.WinDLL('user32',use_last_error=True); k=C.WinDLL('kernel32',use_last_error=True)
u.CreateDesktopW.restype=W.HANDLE; u.CreateDesktopW.argtypes=[W.LPCWSTR,W.LPCWSTR,C.c_void_p,W.DWORD,W.DWORD,C.c_void_p]
class SI(C.Structure): _fields_=[('cb',W.DWORD),('r',W.LPWSTR),('desk',W.LPWSTR),('title',W.LPWSTR),('x',W.DWORD),('y',W.DWORD),('xs',W.DWORD),('ys',W.DWORD),('xc',W.DWORD),('yc',W.DWORD),('fa',W.DWORD),('flags',W.DWORD),('show',W.WORD),('cbr2',W.WORD),('r2',C.c_void_p),('i',W.HANDLE),('o',W.HANDLE),('e',W.HANDLE)]
class PI(C.Structure): _fields_=[('p',W.HANDLE),('t',W.HANDLE),('pid',W.DWORD),('tid',W.DWORD)]
_desk=None
def desk():
    global _desk
    if not _desk:
        _desk=u.CreateDesktopW('reafmodlab',None,None,0,0x10000000,None)
        if not _desk: raise C.WinError(C.get_last_error())
    return _desk
class Reaper:
    def __init__(s,*args,cfg=LAB/'reaper/cfg/reaper.ini',visible=False):
        si=SI(); si.cb=C.sizeof(SI); pi=PI()
        if visible: si.flags,si.show=1,7 # on the real desktop, minimised and without taking focus: only there can the window be drawn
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
def capture(pid,title,path):
    """Picture of a window, also when it is off-screen. Needs the real desktop."""
    import struct, zlib
    g=C.WinDLL('gdi32'); found=[]; T=C.WINFUNCTYPE(W.BOOL,W.HWND,W.LPARAM)
    def cb(h,_):
        p=W.DWORD(); u.GetWindowThreadProcessId(h,C.byref(p)); b=C.create_unicode_buffer(300); u.GetWindowTextW(h,b,300)
        if p.value==pid and u.IsWindowVisible(h) and (b.value.startswith(title) if title else b.value==''): found.append(h)
        return True
    u.EnumWindows(T(cb),0)
    if not found: return None
    h=found[0]; r=W.RECT(); u.GetClientRect(h,C.byref(r)); w,t=r.right,r.bottom
    u.GetDC.restype=g.CreateCompatibleDC.restype=g.CreateCompatibleBitmap.restype=g.SelectObject.restype=C.c_void_p
    dc=C.c_void_p(u.GetDC(None)); m=C.c_void_p(g.CreateCompatibleDC(dc)); bm=C.c_void_p(g.CreateCompatibleBitmap(dc,w,t)); g.SelectObject(m,bm); u.PrintWindow(h,m,3)
    class BI(C.Structure): _fields_=[('s',W.DWORD),('w',W.LONG),('h',W.LONG),('p',W.WORD),('b',W.WORD),('c',W.DWORD),('i',W.DWORD),('x',W.LONG),('y',W.LONG),('u',W.DWORD),('m',W.DWORD)]
    bi=BI(40,w,-t,1,32,0,0,0,0,0,0); buf=C.create_string_buffer(w*t*4); g.GetDIBits(m,bm,0,t,buf,C.byref(bi),0); g.DeleteObject(bm); g.DeleteDC(m); u.ReleaseDC(None,dc)
    b=buf.raw; px=bytearray(w*t*3); px[0::3],px[1::3],px[2::3]=b[2::4],b[1::4],b[0::4]
    part=lambda n,x: struct.pack('>I',len(x))+n+x+struct.pack('>I',zlib.crc32(n+x))
    pathlib.Path(path).write_bytes(b'\x89PNG\r\n\x1a\n'+part(b'IHDR',struct.pack('>IIBBBBB',w,t,8,2,0,0,0))+part(b'IDAT',zlib.compress(b''.join(b'\0'+px[i*w*3:(i+1)*w*3] for i in range(t))))+part(b'IEND',b'')); return w,t
def idle():
    """Seconds since someone last used the PC."""
    class L(C.Structure): _fields_=[('s',W.UINT),('t',W.DWORD)]
    x=L(C.sizeof(L)); u.GetLastInputInfo(C.byref(x)); return ((k.GetTickCount()&0xFFFFFFFF)-x.t&0xFFFFFFFF)/1000
class StudioGUI(Reaper):
    """Real (qwindows) FMOD Studio on the hidden desktop."""
    def __init__(s,version,project):
        desk(); si=SI(); si.cb=C.sizeof(SI); si.desk='WinSta0\\reafmodlab'; pi=PI(); log=LAB/'out'/('gui-'+version); log.mkdir(parents=True,exist_ok=True)
        cmd='"C:\\Program Files\\FMOD SoundSystem\\FMOD Studio %s\\FMOD Studio.exe" -log-dir "%s" "%s"'%(version,log,project)
        if not k.CreateProcessW(None,C.create_unicode_buffer(cmd),None,None,False,0,None,None,C.byref(si),C.byref(pi)): raise C.WinError(C.get_last_error())
        s.h,s.pid=pi.p,pi.pid
