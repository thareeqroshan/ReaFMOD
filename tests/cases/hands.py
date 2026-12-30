"""Builds a layered event from an empty start by pressing and typing in the window. Real desktop, off-screen. argv: version"""
import sys; from applab import *; from reaperlab import idle
if idle()<300 and '--now' not in sys.argv: sys.exit('Someone is using this PC. Try later, or add --now.')
FILE=LAB/'reaper/cfg/ReaFMOD presets.json'; FILE.unlink(missing_ok=True); a=App(sys.argv[1],'Hands',window=True); PAUSE='local t=reaper.time_precise() wait(function() return reaper.time_precise()-t>.6 end) '
rows=lambda: a.lua(PAUSE+'local function f(l) local o={} for i,x in ipairs(l) do o[i]={W.rows[x.t].n,x.v,#x.rows>0 and f(x.rows) or 0} end return o end return f(C.rows)')
try:
    a.lua('for i,n in ipairs{"whoosh","cloth","land"} do local o=({0,.062,.358})[i] track(n,{3+o,5+o+(i>1 and .004 or 0)}) end for i=0,1 do region("jump",3+2*i,4+2*i,i+1) end matrix() settings("$track_$region_$regionnumber",8,3) C.load() ready()')
    check('starts with one event per file',rows(),[['Event','$track_$region_$regionnumber',0]])
    a.lua('fill("$track_$region_$regionnumber","x") fill("x","x$") U.show(find("Event"),"x$")'); a.lua(PAUSE+'press("x$region")'); check('typed x$ and chose $region',rows()[0][1],'x$region'); a.lua('fill("x$region","SFX/$region")'); check('typed a folder',rows()[0][1],'SFX/$region')
    a.lua('press("+ Add")'); a.lua(PAUSE+'press("Timeline")'); a.lua(PAUSE+'press("+",2)'); a.lua(PAUSE+'press("Audio Track")'); check('added a Timeline, and a track in it',rows()[0][2],[['Timeline','',[['Audio Track','$track',0]]]])
    a.lua('U.close()'); a.lua(PAUSE); a.shot('h_ready')
    print(json.dumps(a.lua(PAUSE+'press("Render to FMOD") wait(function() return C.status and not C.busy end,60) return C.status'))); t=a.tree(); print(json.dumps(t)); check('one event, three timed tracks',[(x[0],[(g[0],g[1][0][0],g[1][0][1]) for g in x[1]]) for x in t],[('SFX/jump',[('whoosh','MultiSound',0),('cloth','MultiSound',.062),('land','MultiSound',.358)])])
    a.lua('press("+",2)'); a.lua('fill("search","tempo")'); a.lua(PAUSE+'press("Tempo Marker")'); check('searched and added a Tempo Marker',rows()[0][2][0][2][1],['Tempo Marker','$tempo',0]); a.lua(PAUSE); a.shot('h_tempo'); a.lua('U.close()')
    a.lua('press("×",4)'); check('removed again',len(rows()[0][2][0][2]),1)
    a.lua('press("+ Add")'); a.lua(PAUSE+'press("Another Event")'); check('another event, in the same folder',rows()[1],['Event','SFX/$region',0]); a.lua('press("×",4)'); check('one event left',len(rows()),1)
    a.lua(PAUSE+'press("Render to FMOD") wait(function() return C.status and not C.busy end,60)'); check('rendering again adds nothing',a.lua('return {C.result.new,C.result.updated,C.result.new_files,C.result.changed_files}'),[0,0,0,0]); a.shot('h_done')
    a.lua('C.rows={} C.load() ready()'); check('the setup is stored in the project',rows()[0][:2],['Event','SFX/$region']); check('bank build',a.build(),0)
    # every + offers what comes next, and nothing else
    a.lua('C.rows={Event("$region",Sheet("RPM",Track("$track")))} settle()'); a.lua('press("+",3)'); a.lua(PAUSE); a.shot('h_sheet'); a.lua('press("Single Instrument")'); a.lua(PAUSE); a.shot('h_places'); check('an instrument on a parameter sheet comes with a Position',rows()[0][2][0][2][0][2],[['Single Instrument','',[['Position','',0]]]])
    check('that waits for its value',a.lua('settle() return C.wrong(find("Position"))'),'empty'); a.lua('fill("","$regionnumber",2) settle()'); check('and has it',(rows()[0][2][0][2][0][2][0][2],a.lua('return #C.problems')),([['Position','$regionnumber',0]],0)); a.lua(PAUSE); a.shot('h_placed')
    # presets
    named=lambda: a.lua('return {C.preset or "-",C.rows[1].v,C.differs()}')
    a.lua('press("Preset")'); a.lua(PAUSE+'press("Save as new preset…")'); a.lua(PAUSE+'fill("name","Engine")'); a.lua(PAUSE+'press("Save")'); check('saved as a preset',named(),['Engine','$region',False])
    a.lua('fill("$region","Cars/$region") settle()'); check('changed',named(),['Engine','Cars/$region',True]); a.lua('press("Preset")'); a.lua(PAUSE+'press("No preset") settle()'); check('no preset',named()[0],'-'); a.lua('press("Preset")'); a.lua(PAUSE); a.shot('h_presets'); a.lua('press("Engine") settle()'); check('the change is still there',named(),['Engine','Cars/$region',True])
    a.lua('press("Save") settle()'); check('Save puts it in the preset',(named(),'Cars/$region' in FILE.read_text()),(['Engine','Cars/$region',False],True)); a.lua('fill("$region","Bikes/$region") settle()'); a.lua('press("Preset")'); a.lua(PAUSE+'press("Go back to the saved preset") settle()'); check('and back to it',named(),['Engine','Cars/$region',False])
finally: a.close(); FILE.unlink(missing_ok=True); done()
