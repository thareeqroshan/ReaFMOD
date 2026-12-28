"""Pictures of the window in different situations, saved in out/. Uses the real desktop, off-screen, so run it when nobody is working. argv: version"""
import sys; from applab import *; from reaperlab import idle
if idle()<300 and '--now' not in sys.argv: sys.exit('Someone is using this PC. Try later, or add --now.')
a=App(sys.argv[1],'Window',window=True)
PAUSE='local t=reaper.time_precise() wait(function() return reaper.time_precise()-t>.5 end)'
def shot(n): a.lua(PAUSE); print(n,a.shot(n))
try:
    a.lua('C.load() ready()'); shot('0_new_project')
    a.lua('for i,n in ipairs{"whoosh","cloth","land"} do local o=({0,.062,.358})[i] track(n,{3+o,5+o+(i>1 and .004 or 0),7+o+(i>1 and .011 or 0)}) end for i=0,2 do region("jump",3+2*i,4+2*i,i+1) end matrix() settings("$track_$region_$regionnumber",8,3)')
    a.lua('C.rows={C.row("Event","Event","SFX/$region")} settle()'); shot('1_one_row')
    a.lua('press("▾",2)'); shot('1b'); print('popup',a.shot('1b_wildcards',True)); print([w for w in a.reaper.titles()]); a.lua('press("$track")')
    a.lua('C.rows={C.row("Event","Event","SFX/$region",{C.row("GroupTrack","Audio Track","$track",{C.row("set:start","Position","$position")})})} settle()'); shot('2_layers')
    a.lua('render()',120); shot('2b_layers_rendered')
    a.lua('press("+ Add")'); shot('3_add'); a.lua('fill("search","com")'); shot('4_search'); a.lua('press("Compressor")')
    a.lua('C.rows={C.row("Event","Event","SFX/$region",{C.row("link:banks","Bank","Nope",nil,"Bank"),C.row("EventSound","Event Instrument","")})} settle()'); shot('5_problems')
    a.lua('for i=1,3 do reaper.DeleteProjectMarker(0,i,true) end for i=0,4 do region("Loop "..i,i*2,i*2+2,20+i) end for i=0,30 do reaper.AddProjectMarker2(0,false,.1+i*.3,0,"PA_"..i,100+i,0) end reaper.Main_OnCommand(40297,0) for i=0,2 do reaper.SetTrackSelected(reaper.GetTrack(0,i),true) end settings("$project_$track",128,1)')
    a.lua('''C.rows={C.row("Event","Event","Music/level1",{C.row("NamedMarker","Destination Marker","$marker"),C.row("LoopRegion","Loop Region","$region",{C.row("ParameterCondition","Parameter Condition","Section = $regionnumber")}),C.row("GroupTrack","Audio Track","$track",{C.row("auto:volume","Volume Automation","$track_Volume")})})} settle()'''); shot('6_music')
    a.fmod.kill(); a.fmod.wait(); a.lua(PAUSE*3); shot('7_no_fmod')
finally: a.close()
