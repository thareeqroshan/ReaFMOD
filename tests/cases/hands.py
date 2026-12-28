"""Builds a layered event from an empty start by pressing and typing in the window. Real desktop, off-screen. argv: version"""
import sys; from applab import *; from reaperlab import idle
if idle()<300 and '--now' not in sys.argv: sys.exit('Someone is using this PC. Try later, or add --now.')
a=App(sys.argv[1],'Hands',window=True); PAUSE='local t=reaper.time_precise() wait(function() return reaper.time_precise()-t>.6 end) '
rows=lambda: a.lua(PAUSE+'local function f(l) local o={} for i,x in ipairs(l) do o[i]={x.n,x.v,#x.rows>0 and f(x.rows) or 0} end return o end return f(C.rows)')
try:
    a.lua('for i,n in ipairs{"whoosh","cloth","land"} do local o=({0,.062,.358})[i] track(n,{3+o,5+o+(i>1 and .004 or 0)}) end for i=0,1 do region("jump",3+2*i,4+2*i,i+1) end matrix() settings("$track_$region_$regionnumber",8,3) C.load() ready()')
    check('starts with one event per file',rows(),[['Event','$track_$region_$regionnumber',0]])
    a.lua('fill("Event Folder","SFX")'); a.lua('fill("$track_$region_$regionnumber","x") fill("x","x$")'); a.lua(PAUSE+'press("$region")'); check('typed x$ and chose $region',rows()[0][1],'x$region'); a.lua('fill("x$region","$region")'); check('typed the folder',a.lua('return C.folder.v'),'SFX')
    a.lua('press("+ Add")'); a.lua(PAUSE+'press("Audio Track")'); check('added Audio Track',rows()[0][2],[['Audio Track','$track',0]])
    a.lua('press("+",2)'); a.lua(PAUSE+'press("Position")'); check('Position went into the track, with $position filled in',rows()[0][2][0][2],[['Position','$position',0]]); a.shot('h_ready')
    print(json.dumps(a.lua(PAUSE+'press("Render to FMOD") wait(function() return C.status and not C.busy end,60) return C.status'))); t=a.tree(); print(json.dumps(t)); check('one event, three timed tracks',[(x[0],[(g[0],g[1][0][0],g[1][0][1]) for g in x[1]]) for x in t],[('SFX/jump',[('whoosh','MultiSound',0),('cloth','MultiSound',.062),('land','MultiSound',.358)])])
    a.lua('press("+ Add")'); a.lua('fill("search","lfo")'); a.lua(PAUSE+'press("LFO")'); check('searched and added an LFO',rows()[0][2][1],['LFO','Volume',0]); a.lua('press("▾",5)'); a.shot('h_lfo',True); a.lua(PAUSE+'press("Pitch")'); check('LFO list shows what it can move',rows()[0][2][1],['LFO','Pitch',0])
    a.lua('press("×",4)'); check('removed again',len(rows()[0][2]),1)
    a.lua('press("+ Add")'); a.lua(PAUSE+'press("Another Event")'); check('another event',rows()[1],['Event','$region',0]); a.lua('press("×",4)'); check('one event left',len(rows()),1)
    a.lua(PAUSE+'press("Render to FMOD") wait(function() return C.status and not C.busy end,60)'); check('rendering again adds nothing',a.lua('return {C.result.new,C.result.updated,C.result.written}'),[0,1,0]); a.shot('h_done')
    a.lua('C.rows={} C.load() ready()'); check('the setup is stored in the project',rows()[0][:2]+[a.lua('return C.folder.v')],['Event','$region','SFX']); check('bank build',a.build(),0)
    # + on a Parameter row offers what still makes sense there
    a.lua('C.rows={C.row("Event","Event","$region",{C.row("ParameterProxy","Parameter","Surface")})} settle() press("+",2)'); a.lua(PAUSE); a.shot('h_parameter'); a.lua(PAUSE+'press("Labels")'); check('Labels, one press away',rows()[0][2],[['Parameter','Surface',[['Labels','',0]]]])
    a.lua('fill("","grass, stone") settle() press("+",2)'); a.lua(PAUSE); a.shot('h_labels'); check('labels decide the range, so no Minimum, Maximum or second Labels',a.lua('local o={} for i,n in ipairs{"Labels","Minimum","Maximum","Parameter Type"} do o[i]=pcall(press,n) end press("Initial Value") return o'),[False]*4)
    check('Initial Value instead',rows()[0][2][0][2],[['Labels','grass, stone',0],['Initial Value','',0]])
    a.lua('C.rows={C.row("Event","Event","$region",{C.row("ParameterProxy","Parameter","RPM",{C.row("set:minimum","Minimum","1200")})})} settle() press("+",2)'); a.lua(PAUSE); a.shot('h_range'); a.lua('press("Maximum")'); check('Maximum next to Minimum',[x[0] for x in rows()[0][2][0][2]],['Minimum','Maximum'])
finally: a.close(); done()
