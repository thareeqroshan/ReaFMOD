"""Clicks in the boxes and lists with the real mouse, so nobody can use the PC for half a minute. Every click checks first that the window under the mouse is ReaFMOD's. argv: version"""
import sys; from applab import *; from reaperlab import idle, u, W, C
if idle()<300 and '--now' not in sys.argv: sys.exit('Someone is using this PC. Try later, or add --now.')
a=App(sys.argv[1],'Clicks',window=True); PAUSE='local t=reaper.time_precise() wait(function() return reaper.time_precise()-t>%s end) '; X,Y=200,60; ESC,TAB=0x1B,0x09
u.WindowFromPoint.restype=W.HWND; u.WindowFromPoint.argtypes=[W.POINT]; was=W.POINT(); u.GetCursorPos(C.byref(was)); last=None
def click(x,y): # in the window
    global last; now=W.POINT(); u.GetCursorPos(C.byref(now))
    if last and (now.x,now.y)!=last: raise RuntimeError('somebody moved the mouse')
    p=W.DWORD(); h=u.WindowFromPoint(W.POINT(X+x,Y+y)); u.GetWindowThreadProcessId(h,C.byref(p))
    if p.value!=a.reaper.pid: raise RuntimeError('another window is there')
    u.SetCursorPos(X+x,Y+y); last=(X+x,Y+y); time.sleep(.25); u.mouse_event(2,0,0,0,0); time.sleep(.09); u.mouse_event(4,0,0,0,0); a.lua(PAUSE%.6)
v=lambda i=1: a.lua('return C.rows[1]'+('.v' if i==1 else '.rows[1].v')); listed=lambda: [x[1] for x in a.lua('return U.listed()') if x[0]=='>']
EVENT,SHEET,FRONT,NAME=139,174,290,500; line=lambda y,n: y+36+(n-1)*23 # the middle of a line in the list under a row
try:
    a.js('''var w=P.workspace,f=P.create("EventFolder");f.name="Player";f.folder=w.masterEventFolder;var e=P.create("Event");e.name="Footsteps";e.folder=f;f=P.create("EventFolder");f.name="UI";f.folder=w.masterEventFolder;w.addGameParameter({name:"Speed",type:P.parameterType.User,min:0,max:10});return 1''')
    a.lua('track("grass",{1}) region("step",1,1.5,1) matrix() settings("$track_$region",8,3) C.load() AT=%d KEYS=true ready() C.rows={Event("$region",Sheet("RPM"))} settle()'%X)
    find=[]; T=C.WINFUNCTYPE(W.BOOL,W.HWND,W.LPARAM)
    def cb(h,_):
        p=W.DWORD(); u.GetWindowThreadProcessId(h,C.byref(p)); b=C.create_unicode_buffer(99); u.GetWindowTextW(h,b,99)
        if p.value==a.reaper.pid and u.IsWindowVisible(h) and b.value=='ReaFMOD': find.append(h)
        return True
    u.EnumWindows(T(cb),0); u.SetWindowPos(find[0],W.HWND(-1),0,0,0,0,0x13); time.sleep(.5); r=W.RECT(); u.GetWindowRect(find[0],C.byref(r)); check('the window is where the mouse goes',(r.left,r.top),(X,Y))
    click(FRONT,EVENT); a.shot('c_front'); check('a click on the folder opens the folders',listed(),['No folder/','Player/','UI/']); click(400,line(EVENT,2)); check('a click on one takes it',(v(),listed()),('Player/$region',[]))
    click(NAME,EVENT); check('a click on the name opens the names',listed()[:1],['Footsteps']); check('nothing has changed yet',v(),'Player/$region')
    click(FRONT,EVENT); check('from the name to the folder',listed()[:1],['No folder/']); click(NAME,EVENT); check('and back',listed()[:1],['Footsteps']); click(FRONT,EVENT); a.keys('Deep/Down'); check('typed a folder',listed(),['Down/']); click(400,650); check('a click somewhere else keeps it',(v(),listed()),('Deep/Down/$region',[]))
    click(FRONT,EVENT); a.keys('pla'); click(400,line(EVENT,3)); check('typed a part, and clicked what it finds',v(),'Player/$region')
    click(FRONT,SHEET); a.shot('c_sheet'); check('the folders for a parameter',listed(),['Same as the event/','No folder/']); click(400,line(SHEET,2)); check('no folder',v(2),'/RPM'); click(FRONT,SHEET); click(400,line(SHEET,1)); check('same as the event',v(2),'RPM')
    click(NAME,SHEET); a.keys('x'); check('typed where the click was: at the end of a short name',v(2),'RPMx'); a.keys(ESC); check('Escape',v(2),'RPM')
    click(NAME,SHEET); a.lua(PAUSE%.5); click(400,line(SHEET,2)); check('chose Speed, which is there',v(2),'/Speed')
    a.lua('C.rows[1].rows[1].v="A_very_long_name_that_does_not_fit_into_this_box" settle()'); click(330+60,SHEET); a.shot('c_long'); a.keys('x'); check('a click into a long name goes to its end',v(2),'A_very_long_name_that_does_not_fit_into_this_boxx'); a.shot('c_long_x'); a.keys(ESC)
except Exception as e: print('!!',str(e)[:1500]); a.shot('c_fail'); check('ran',False)
finally: u.SetCursorPos(was.x,was.y); a.close(); done()
