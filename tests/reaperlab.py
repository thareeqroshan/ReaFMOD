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
    def __init__(s,*args,cfg=LAB/'reaper/cfg/reaper.ini'):
        desk(); si=SI(); si.cb=C.sizeof(SI); si.desk='WinSta0\\reafmodlab'; pi=PI()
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
    def wait_file(s,path,timeout=30):
        t=time.time(); path=pathlib.Path(path)
        while time.time()-t<timeout:
            if path.exists() and path.stat().st_size: time.sleep(.1); return path.read_text(encoding='utf-8',errors='replace')
            if not s.running(): return 'REAPER exited early'
            time.sleep(.1)
        return 'TIMEOUT windows=%r'%s.windows()
class StudioGUI(Reaper):
    """Real (qwindows) FMOD Studio on the hidden desktop."""
    def __init__(s,version,project):
        desk(); si=SI(); si.cb=C.sizeof(SI); si.desk='WinSta0\\reafmodlab'; pi=PI(); log=LAB/'out'/('gui-'+version); log.mkdir(parents=True,exist_ok=True)
        cmd='"C:\\Program Files\\FMOD SoundSystem\\FMOD Studio %s\\FMOD Studio.exe" -log-dir "%s" "%s"'%(version,log,project)
        if not k.CreateProcessW(None,C.create_unicode_buffer(cmd),None,None,False,0,None,None,C.byref(si),C.byref(pi)): raise C.WinError(C.get_last_error())
        s.h,s.pid=pi.p,pi.pid
