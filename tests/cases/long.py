"""Long music files: what a render needs, and that REAPER goes on in between. argv: version"""
import sys; from applab import *; a=App(sys.argv[1],'Long'); print('=====',sys.argv[1])
try:
    wav(WORK/'long.wav',600,48000,2); a.lua('for i=1,3 do local T=track("stem"..i,{0},"long.wav") reaper.SetMediaItemInfo_Value(reaper.GetTrackMediaItem(T,0),"D_LENGTH",600) end region("Music",0,600,1) matrix() settings("$track",8,3) reaper.GetSetProjectInfo(0,"RENDER_CHANNELS",2,true) C.load() ready() C.rows={Event("Music",Timeline(Track("$track")))} C.changed() settle()',120)
    GO='''collectgarbage() local base,most,gap,last=collectgarbage("count"),0,0,nil local said={} local t=reaper.time_precise() RES=nil C.render(function(x) RES=x end)
      wait(function() local now=reaper.time_precise() most=math.max(most,collectgarbage("count")-base) if last and C.progress and not C.progress:find("^Rend") then gap=math.max(gap,now-last) end last=now if C.progress then said[C.progress:match("^%a+ ?%a*")]=true end return RES or C.status and C.status.bad and not C.busy end,500)
      local o={} for k in pairs(said) do o[#o+1]=k end table.sort(o) return {C.status.text,math.floor(most/1024),math.floor(gap*1000),math.floor(reaper.time_precise()-t),table.concat(o,", ")}'''
    for n in ('the first time','again, the same sound'): r=a.lua(GO,600); print('%s: %s\n   memory %d MB, longest standstill after the render %d ms, all of it %d s\n   says: %s'%(n,*r)); check(n+': needs little memory',r[1]<60)
    print([f.stat().st_size>>20 for f in a.assets.rglob('*.wav')])
finally: a.close(); done()
