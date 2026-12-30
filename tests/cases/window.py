"""Pictures of the window in different situations, saved in out/. Uses the real desktop, off-screen, so run it when nobody is working. argv: version"""
import sys; from applab import *; from reaperlab import idle
if idle()<300 and '--now' not in sys.argv: sys.exit('Someone is using this PC. Try later, or add --now.')
a=App(sys.argv[1],'Window',window=True)
PAUSE='local t=reaper.time_precise() wait(function() return reaper.time_precise()-t>.5 end)'
def shot(n): a.lua(PAUSE); print(n,a.shot(n))
try:
    a.lua('C.load() ready()'); shot('0_new_project')
    a.lua('for i,n in ipairs{"whoosh","cloth","land"} do local o=({0,.062,.358})[i] track(n,{3+o,5+o+(i>1 and .004 or 0),7+o+(i>1 and .011 or 0)}) end for i=0,2 do region("jump",3+2*i,4+2*i,i+1) end matrix() settings("$track_$region_$regionnumber",8,3)')
    a.lua('C.rows={Event("SFX/$region")} settle()'); shot('1_one_row')
    a.lua('U.show(find("Event"))'); shot('1b_list'); a.lua('press("$track")')
    a.lua('C.rows={Event("SFX/$region",Timeline(Track("$track")))} settle()'); shot('2_layers')
    a.lua('render()',120); shot('2b_layers_rendered')
    a.js('var e=E("jump")[0];P.deleteObject(e.groupTracks[1]);return 1'); a.lua('settle()'); shot('2c_removed'); a.lua('C.render()'); a.lua('wait(function() return C.busy end,20)'); print('busy',a.shot('2d_busy')); a.lua('wait(function() return not C.busy end,60) settle()')
    a.lua('press("+ Add")'); shot('3_add'); a.lua('fill("search","sheet")'); shot('4_search'); a.lua('press("Action Sheet")'); shot('4b_actions'); a.lua('C.rows={Event("UI/$region",Actions("Concurrent",Single()))} settle()'); shot('4c_actions')
    a.lua('C.rows={Event("SFX/$region",Timeline(Track("$track",Multi("",C.row("position","$track"),C.row("condition","Surface"),C.row("loop","maybe"))),Track("$foo"),C.row("LoopRegion","$track")),C.row("bank",""),C.row("only","*_loop"))} settle()'); shot('5_problems')
    a.lua('C.rows={Event("SFX/$region",Sheet("Surface"),Timeline(Track("$track",Multi("",C.row("condition","Surface = $track")),C.row("volume","$track_Volume"))))} settle() WIDTH=480 HEIGHT=760'); shot('5b_narrow'); a.lua('WIDTH=760 HEIGHT=700')
    a.lua('for i=1,3 do reaper.DeleteProjectMarker(0,i,true) end for i=0,4 do region("Loop "..i,i*2,i*2+2,20+i) end for i=0,30 do reaper.AddProjectMarker2(0,false,.1+i*.3,0,"PA_"..i,100+i,0) end reaper.Main_OnCommand(40297,0) for i=0,2 do reaper.SetTrackSelected(reaper.GetTrack(0,i),true) end settings("$project_$track",128,1)')
    a.lua('''C.rows={Event("Music/level1",Timeline(C.row("NamedMarker","$marker"),C.row("LoopRegion","$region",{C.row("condition","Section = $regionnumber")}),Track("$track",C.row("volume","$track_Volume"))),Actions("Consecutive",Single()))} settle()'''); shot('6_music')
    a.fmod.kill(); a.fmod.wait(); a.lua(PAUSE*3); shot('7_no_fmod')
finally: a.close()
