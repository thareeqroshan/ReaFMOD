"""What is selected in FMOD's Events browser, and two ReaFMOD windows with one FMOD project. Real desktop, off-screen. argv: version"""
import sys; from applab import *; from reaperlab import idle, Reaper
if idle()<300 and '--now' not in sys.argv: sys.exit('Someone is using this PC. Try later, or add --now.')
a=App(sys.argv[1],'Together',window=True,studio=(1100,860)); other=None
selected=lambda: a.lua('C.ask_names() C.choices("Event") local t=reaper.time_precise() wait(function() return reaper.time_precise()-t>1.5 end) local f repeat coroutine.yield() f=C.choices("Event") until f for _,x in ipairs(f) do if x.now then return x.n end end return "nothing"')
try:
    a.lua('track("whoosh",{3,5}) region("jump",3,4,1) region("land",5,6,2) matrix() settings("$region",8,3) C.load() ready()')
    a.js('var r=P.workspace.masterEventFolder,p=P.create("EventFolder"),s=P.create("EventFolder"),e=P.create("Event");p.name="Player";p.folder=r;s.name="Steps";s.folder=p;e.name="grass";e.folder=s;studio.window.navigateTo(e);return 1'); time.sleep(1)
    check('an event is selected',selected(),'Player/Steps/grass')
    a.js('studio.window.navigateTo(M.EventFolder.findInstances().filter(function(f){return f.name=="Player"})[0]);return 1'); time.sleep(1)
    check('a folder is selected',selected(),'Player/')
    other=Reaper(str(LAB.parent/'ReaFMOD/ReaFMOD.lua'),visible=True); time.sleep(8)
    slots=a.js('return Object.keys(globalThis).filter(function(k){return k.indexOf("__reafmod_")===0}).length'); check('two windows, two places in FMOD',slots,2)
    a.lua('C.rows[1].v="Player/Steps/$region" settle()')
    for i in range(6): r=a.lua('local x=render() return {x.new or -1,x.updated or -1,x.failed or "",#(x.problems or {})}',120); check('render %d next to another ReaFMOD'%(i+1),r,[2,0,'',0] if i==0 else [0,0,'',0])
    check('only what was asked for',sorted(x[0] for x in a.tree()),['Player/Steps/grass','Player/Steps/jump','Player/Steps/land'])
finally: other and other.kill(); a.close(); done()
