"""Everything + Add offers can really be made, in every kind of row, and a second look finds it again. argv: version"""
import sys; from applab import *; a=App(sys.argv[1],'Menu'); print('=====',sys.argv[1])
TYPED=dict(sheet='RPM = $regionnumber',condition='Level = $regionnumber',crossfade='0.5',output='SFX/Steps',bank='Player') # what somebody types. The rest starts with a text of its own
HOSTS={'Event':'%s','GroupTrack':'C.row("GroupTrack","$track",{%s})','LoopRegion':'C.row("LoopRegion","$region",{%s})',**{t:'C.row("GroupTrack","All",{C.row("%s","x$regionnumber",{%%s})})'%t for t in ('SingleSound','MultiSound','SoundScatterer','ProgrammerSound')}}
try:
    a.lua('track("steps",{1,3,5}) for i=0,2 do region("step",1+i*2,1.5+i*2,i+1) end reaper.AddProjectMarker2(0,false,1,0,"cue",1,0) matrix() settings("$track_$region_$regionnumber",8,3) C.load() ready()')
    n=0
    for host,inside in HOSTS.items():
        offered=a.lua('local o={} for i,x in ipairs(W.menu(C.row("%s",""))) do o[i]=x.t end local has=C.row("%s","",{C.row("sheet","RPM = 1")}) for _,x in ipairs(W.menu(has)) do if x.t=="crossfade" then o[#o+1]=x.t end end return o'%(host,host)); print(host,offered)
        for t in offered:
            n+=1; row='C.row("%s",%s)'%(t,json.dumps(TYPED[t]) if t in TYPED else 'W.rows["%s"].v'%t)
            if t=='crossfade': row='C.row("sheet","%s"),'%TYPED['sheet']+row
            r=a.lua('local o={} C.rows={C.row("Event","T%d",{%s})} settle() local x=render() settle() plan.each(C.rows,function(row) o[#o+1]=C.wrong(row) end) return {x.problems or x.failed,C.expect(),o,x.new}'%(n,inside%row),120)
            if r!=[{},'No changes',{},1]: check('%s in %s'%(t,host),r)
        if host=='Event': made=a.js('return ["GroupTrack","SingleSound","MultiSound","SoundScatterer","ProgrammerSound","ParameterCondition","NamedMarker","LoopRegion","TempoMarker"].filter(function(t){return !M[t].findInstances().some(function(o){return o.isValid})}).concat(M.Event.findInstances().filter(function(e){return e.mixerInput.output.name==="Steps"||e.banks.length}).length)'); check('they are in FMOD',made,[2])
    check('%d offered, all made and found again'%n,n>30); check('nothing broken in FMOD',a.js('return M.Event.findInstances().filter(function(e){return !e.isValid}).length'),0); check('bank build',a.build(),0)
finally: a.close(); done()
