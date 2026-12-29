"""Builds a layered event from an empty start by pressing and typing in the window. Real desktop, off-screen. argv: version"""
import sys; from applab import *; from reaperlab import idle
if idle()<300 and '--now' not in sys.argv: sys.exit('Someone is using this PC. Try later, or add --now.')
a=App(sys.argv[1],'Hands',window=True); PAUSE='local t=reaper.time_precise() wait(function() return reaper.time_precise()-t>.6 end) '
rows=lambda: a.lua(PAUSE+'local function f(l) local o={} for i,x in ipairs(l) do o[i]={W.rows[x.t].n,x.v,#x.rows>0 and f(x.rows) or 0} end return o end return f(C.rows)')
try:
    a.lua('for i,n in ipairs{"whoosh","cloth","land"} do local o=({0,.062,.358})[i] track(n,{3+o,5+o+(i>1 and .004 or 0)}) end for i=0,1 do region("jump",3+2*i,4+2*i,i+1) end matrix() settings("$track_$region_$regionnumber",8,3) C.load() ready()')
    check('starts with one event per file',rows(),[['Event','$track_$region_$regionnumber',0]])
    a.lua('fill("Event Folder","SFX")'); a.lua('fill("$track_$region_$regionnumber","x") fill("x","x$") U.show(find("Event"),"x$")'); a.lua(PAUSE+'press("x$region")'); check('typed x$ and chose $region',rows()[0][1],'x$region'); a.lua('fill("x$region","$region")'); check('typed the folder',a.lua('return C.folder.v'),'SFX')
    a.lua('press("+ Add")'); a.lua(PAUSE+'press("Audio Track")'); check('added Audio Track',rows()[0][2],[['Audio Track','$track',0]])
    a.lua('U.close()'); a.lua(PAUSE); a.shot('h_ready')
    print(json.dumps(a.lua(PAUSE+'press("Render to FMOD") wait(function() return C.status and not C.busy end,60) return C.status'))); t=a.tree(); print(json.dumps(t)); check('one event, three timed tracks',[(x[0],[(g[0],g[1][0][0],g[1][0][1]) for g in x[1]]) for x in t],[('SFX/jump',[('whoosh','MultiSound',0),('cloth','MultiSound',.062),('land','MultiSound',.358)])])
    a.lua('press("+ Add")'); a.lua('fill("search","tempo")'); a.lua(PAUSE+'press("Tempo Marker")'); check('searched and added a Tempo Marker',rows()[0][2][1],['Tempo Marker','$tempo',0]); a.lua(PAUSE); a.shot('h_tempo'); a.lua('U.close()')
    a.lua('press("×",3)'); check('removed again',len(rows()[0][2]),1)
    a.lua('press("+ Add")'); a.lua(PAUSE+'press("Another Event")'); check('another event',rows()[1],['Event','$region',0]); a.lua('press("×",3)'); check('one event left',len(rows()),1)
    a.lua(PAUSE+'press("Render to FMOD") wait(function() return C.status and not C.busy end,60)'); check('rendering again adds nothing',a.lua('return {C.result.new,C.result.updated,C.result.written}'),[0,0,0]); a.shot('h_done')
    a.lua('C.rows={} C.load() ready()'); check('the setup is stored in the project',rows()[0][:2]+[a.lua('return C.folder.v')],['Event','$region','SFX']); check('bank build',a.build(),0)
    # a crossfade needs places on a parameter sheet, and there is no Position next to a sheet
    a.lua('C.rows={C.row("Event","$region",{C.row("GroupTrack","$track",{C.row("sheet","RPM")})})} settle() press("+",2)'); a.lua(PAUSE); a.shot('h_sheet'); check('no Crossfade yet, no Position and no second sheet',a.lua('local o={} for i,n in ipairs{"Crossfade","Position","Parameter Sheet"} do o[i]=pcall(press,n) end return o'),[False]*3)
    a.lua('fill("RPM","RPM = $regionnumber") settle() press("+",2)'); a.lua(PAUSE); a.lua('press("+",2)'); a.lua(PAUSE); a.shot('h_places'); a.lua('press("Crossfade")'); check('Crossfade, one press away',[x[0] for x in rows()[0][2][0][2]],['Parameter Sheet','Crossfade'])
finally: a.close(); done()
