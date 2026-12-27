"""Rows that point at something else: events in events, sends, snapshots, destinations, instruments in instruments. Also: an event may never play itself. argv: version"""
import sys; from applab import *
a=App(sys.argv[1],'Targets'); print('=====',sys.argv[1])
try:
    a.lua('for i,n in ipairs{"kick","snare"} do track(n,{3,5}) end region("a",3,4,1) region("b",5,6,2) matrix() settings("$track_$region",8,3) C.load() ready()')
    a.js('var s=P.create("Snapshot");s.name="Duck";return 1')
    print('-- the big event comes first in the rows, but needs the small ones')
    a.lua('''C.rows={C.row("Event","Event","Set",{C.row("only","Only files named","none"),C.row("GroupTrack","Audio Track","All",{C.row("EventSound","Event Instrument","Parts/kick_a"),C.row("EventSound","Event Instrument","Parts/snare_b")})}),
      C.row("Event","Event","Parts/$track_$region",{C.row("SnapshotModule","Snapshot Instrument","Duck"),C.row("MixerSend","Send","Verb"),C.row("ReturnTrack","Return Track","Verb",{C.row("SFXReverbEffect","Reverb","Reverb")})})} settle()''')
    print(json.dumps(a.lua('return {C.look.problems,C.problems}'))); check('nothing reported before',a.lua('return #C.look.problems'),0)
    r=a.lua('return render()',120); print(json.dumps(r)[:500]); check('no problems',r['problems'],{})
    check('both events are played',a.js('return E("Set")[0].groupTracks[0].modules.map(function(m){return m.entity+" "+m.event.name+" "+m.isValid}).sort()'),['EventSound kick_a true','EventSound snare_b true'])
    check('snapshot sits next to the audio',a.js('return E("kick_a")[0].groupTracks[0].modules.map(function(m){return m.entity+(m.event?" "+m.event.name:"")}).sort()'),['SingleSound','SnapshotModule Duck'])
    check('send goes to its own event',a.js('return M.MixerSend.findInstances().filter(function(s){return s.isValid}).map(function(s){return s.mixerReturn.returnTrack.event.name}).sort()'),['kick_a','kick_b','snare_a','snare_b'])
    r=a.lua('return render()',120); check('again: nothing new',(r['problems'],r['new'],r['gone'],a.js('return [M.EventSound,M.SnapshotModule,M.MixerSend,M.ReturnTrack].map(function(t){return t.findInstances().filter(function(s){return s.isValid}).length})')),({},0,{},[2,4,4,4]))
    print('-- an event that would play itself')
    a.lua('C.rows={C.row("Event","Event","Parts/kick_a",{C.row("only","Only files named","none"),C.row("GroupTrack","Audio Track","x",{C.row("EventSound","Event Instrument","Parts/kick_a"),C.row("EventSound","Event Instrument","Set")})})} settle()')
    r=a.lua('return render()',120); print(json.dumps(r)[:400]); check('refused, also through another event',sorted(r['problems']),['Parts/kick_a would play itself, so it was left out','Set would play itself, so it was left out']); check('FMOD still answers',a.js('return 1+1'),2)
    print('-- instruments in instruments, a transition with a destination, a labeled parameter')
    a.lua('''C.rows={C.row("Event","Event","Nest",{C.row("GroupTrack","Audio Track","T",{C.row("MultiSound","Multi Instrument","Outer",{C.row("MultiSound","Multi Instrument","$track")})}),C.row("TransitionRegion","Transition Region","here",{C.row("link:destination","Destination","End",nil,"TransitionDestination")}),C.row("NamedMarker","Destination Marker","End"),
      C.row("ParameterProxy","Parameter","Surface",{C.row("set:enumerationLabels","Labels","Grass, Stone, Wood")})})} settle()''')
    r=a.lua('return render()',120); print(json.dumps(r)[:400]); check('no problems',r['problems'],{})
    check('nested',a.js('var m=E("Nest")[0].groupTracks[0].modules;return m.map(function(x){return [x.name,x.sounds.map(function(s){return [s.entity,s.name,s.sounds.length,s.isValid]})]})'),[['Outer',[['MultiSound','kick',2,True],['MultiSound','snare',2,True]]]])
    check('transition goes to the marker made after it',a.js('return E("Nest")[0].timeline.markers.filter(function(m){return m.entity==="TransitionRegion"}).map(function(m){return m.destination&&m.destination.name})'),['End'])
    check('labels',a.js('var p=E("Nest")[0].parameters[0].preset;return [p.enumerationLabels,p.parameterType,p.maximum]'),[['Grass','Stone','Wood'],2,a.js('return E("Nest")[0].parameters[0].preset.maximum')])
    r=a.lua('return render()',120); check('again: nothing new',(r['problems'],r['new'],r['gone'],r['byHand'],a.js('return M.MultiSound.findInstances().filter(function(s){return s.isValid}).length')),({},0,{},{},3))
    check('bank build',a.build(),0)
finally: a.close(); done()
