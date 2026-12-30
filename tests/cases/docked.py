"""ReaFMOD in REAPER's docker: opens there, survives a docker of any size, and still works. Real desktop, first minimised, then off-screen. argv: version"""
import sys; from applab import *; from reaperlab import idle, u, C, W
if idle()<300 and '--now' not in sys.argv: sys.exit('Someone is using this PC. Try later, or add --now.')
INI=LAB/'reaper/cfg/reaper.ini'; was=INI.read_bytes(); INI.write_bytes(b'[REAPER]\r\ndockheight=700\r\n'+was.split(b'\n',1)[1]) # a docker with room
try: a=App(sys.argv[1],'Docked',window=True)
finally: INI.write_bytes(was)
PAUSE='local t=reaper.time_precise() wait(function() return reaper.time_precise()-t>.6 end) '
def show(w,h): # REAPER's own window at a normal size, next to the screen and without taking the focus
    T=C.WINFUNCTYPE(W.BOOL,W.HWND,W.LPARAM); found=[]
    def cb(x,_):
        p=W.DWORD(); u.GetWindowThreadProcessId(x,C.byref(p)); b=C.create_unicode_buffer(80); u.GetClassNameW(x,b,80)
        if p.value==a.reaper.pid and b.value=='REAPERwnd': found.append(x)
        return True
    u.EnumWindows(T(cb),0); u.ShowWindow(W.HWND(found[0]),4); u.SetWindowPos(W.HWND(found[0]),W.HWND(1),6000,60,w,h,0x10)
try:
    a.lua('track("grass",{0,.5}) track("stone",{0,.5}) for i=0,1 do region("step",i*.5,i*.5+.4,i+1) end matrix() settings("$track_$region_$regionnumber",8,3) C.load() ready()')
    check('docked while it runs',a.lua('DOCK=-1 '+PAUSE+'return DOCKED')); print('sizes',a.lua('local o={} for k in pairs(SIZES) do o[#o+1]=k end return o'))
    check('it was very small at first',a.lua('for k in pairs(SIZES) do local w,h=k:match("(%d+)x(%d+)") if tonumber(h)<100 then return true end end return false')); show(1600,1300); time.sleep(1)
    a.lua('DOCK=0 '+PAUSE+'DOCK=nil '+PAUSE); a.lua('DOCK=-1 '+PAUSE); check('out and in again',a.lua('return DOCKED'))
    a.lua('C.rows={Event("Steps",Timeline(Track("$track")))} settle() press("+",3)'); a.lua(PAUSE+'press("Multi Instrument")'); print('sizes',a.lua('local o={} for k in pairs(SIZES) do o[#o+1]=k end return o')); check('+ works in the docker',a.lua('return C.rows[1].rows[1].rows[1].rows[1].t'),'MultiSound')
    now=lambda: a.lua(PAUSE+'return {DOCKED,math.floor(SIZE[1]),math.floor(SIZE[2])}')
    a.lua('reaper.DeleteExtState("ReaFMOD","docker",true) FREE=true'); check('still docked, without anybody holding it there',now()[0]); a.shot('d_docked',popup=False)
    a.lua('press("Undock")'); check('Undock makes a window with the size of a new one',now(),[False,760,700]); a.shot('d_undocked'); check('it remembers the docker',a.lua('return reaper.GetExtState("ReaFMOD","docker")'),'-1')
    a.lua('DOCK=nil FREE=nil WIDTH=900 HEIGHT=640 '+PAUSE+'FREE=true'); check('a window with another size',now(),[False,900,640]); a.lua('press("Dock")'); q=now(); print(q); check('Dock',q[0]); a.lua('press("Undock")'); check('Undock gives this size back',now(),[False,900,640]); a.shot('d_back'); check('and the rows are the same',a.lua('return #C.rows[1].rows[1].rows[1].rows'),1)
finally: a.close(); done()
