"""Everything + Add offers can really be made, in every kind of row, and a second look finds it again. argv: version"""
import sys; from applab import *; a=App(sys.argv[1],'Menu'); print('=====',sys.argv[1])
TYPED=dict(sheet='RPM',condition='Level = $regionnumber',crossfade='0.5',output='SFX/Steps',bank='Player') # what somebody types. The rest starts with a text of its own
INST=('SingleSound','MultiSound','SoundScatterer','ProgrammerSound')
# every kind of row on every sheet it can be on, with the sheet it is offered for
HOSTS=[('Event','nil','%s'),('timeline','nil','Timeline(%s)'),('sheet','nil','Sheet("RPM",%s)'),('ActionSheet','nil','Actions("Concurrent",%s)'),('GroupTrack','nil','Timeline(Track("$track",%s))'),('LoopRegion','nil','Timeline(C.row("LoopRegion","$region",{%s}))')]
HOSTS+=[(t,'Sheet("RPM")',"Sheet('RPM',Track('All',C.row('%s','x$regionnumber',{%%s})))"%t) for t in INST]+[(t,'nil',"Timeline(Track('All',C.row('%s','x$regionnumber',{%%s})))"%t) for t in INST]+[(t,'Actions("Concurrent")',"Actions('Concurrent',C.row('%s','x$regionnumber',{%%s}))"%t) for t in INST if t!='SoundScatterer']
try:
    a.lua('track("steps",{1,3,5}) for i=0,2 do region("step",1+i*2,1.5+i*2,i+1) end reaper.AddProjectMarker2(0,false,1,0,"cue",1,0) matrix() settings("$track_$region_$regionnumber",8,3) C.load() ready()')
    n=0
    for host,sheet,inside in HOSTS:
        offered=a.lua('local o={} for i,x in ipairs(W.menu(C.row("%s",""),%s)) do o[i]=x.t end return o'%(host,sheet)); print(host,sheet,offered)
        for t in offered:
            n+=1; row='C.row("%s",%s)'%(t,json.dumps(TYPED[t]) if t in TYPED else 'W.rows["%s"].v'%t)
            if t=='position' and 'Sheet("RPM' in sheet: row='C.row("position","$regionnumber")'
            if t=='crossfade': row+=',Track("All",Multi("",C.row("position","$regionnumber")))'
            r=a.lua('local o={} C.rows={Event("T%d",%s)} settle() local x=render() settle() plan.each(C.rows,function(row) o[#o+1]=C.wrong(row) end) return {x.problems or x.failed,C.expect(),o,x.new}'%(n,inside%row),120)
            if r!=[{},'Up to date',{},1]: check('%s in %s'%(t,host),r)
    made=a.js('return ["GroupTrack","SingleSound","MultiSound","SoundScatterer","ProgrammerSound","ActionSheet","ParameterCondition","NamedMarker","LoopRegion","TempoMarker"].filter(function(t){return !M[t].findInstances().some(function(o){return o.isValid})}).concat(M.Event.findInstances().filter(function(e){return e.mixerInput.output.name==="Steps"||e.banks.length}).length)'); check('they are in FMOD',made,[2])
    check('%d offered, all made and found again'%n,n>50); check('nothing broken in FMOD',a.js('return M.Event.findInstances().filter(function(e){return !e.isValid}).length'),0); check('bank build',a.build(),0)
finally: a.close(); done()
