"""Where things go in FMOD: what an Event row sets is on the Master track, what sits in a Scatterer or Snapshot Instrument is in there, and only files that changed are read again. argv: version"""
import sys; from applab import *; a=App(sys.argv[1],'Strips'); print('=====',sys.argv[1])
def rows(s): a.lua('C.rows={%s} C.changed() settle()'%s)
def render(): r=a.lua('return render()',120); a.lua('settle()'); return [r.get('problems',r),r.get('byHand'),r.get('gone')]
def state(): return a.lua('local o={} local function go(l,d) for _,n in ipairs(l) do local s,x=C.state(n) if s~="same" or x.kept then local t={} for _,c in pairs(x.set or {}) do t[#t+1]=c.l..": "..(c.from=="" and "" or tostring(c.from).." > ")..tostring(c.to) end table.sort(t) o[#o+1]=(n.n or n.t).." "..s..(#t>0 and " "..table.concat(t,", ") or "")..(x.kept and " keeps "..table.concat(x.kept,", ") or "") end go(n["in"],d+1) end end go(C.nodes,0) return o')
def red(): return a.lua('local o={} local function go(l) for _,x in ipairs(l) do local s=C.wrong(x) if s then o[#o+1]=x.n..": "..s end go(x.rows) end end go(C.rows) return o')
FINE=[{},{},{}]
def quiet(what): check(what+': nothing has changed',(a.lua('return C.expect()'),state()),('No changes',{}))
LOW='var e=E("%s")[0],lo=e.mixerInput,hi=e.mixer.masterBus,ef=function(s){return s.effectChain.effects.filter(function(x){return x.entity!=="MixerBusFader"})};'
def strips(n): return a.js(LOW%n+'var show=function(s){return [s.volume,s.overridingInputFormat,ef(s).map(function(x){return x.entity}),s.modulators.map(function(x){return x.entity+" "+x.nameOfPropertyBeingModulated}),s.automators.map(function(x){return x.nameOfPropertyBeingAutomated+" "+x.automationCurves[0].parameter.presetOwner.name})]};return [show(hi),show(lo),e.is3D(),lo.output.name]')
EMPTY=[0,-1,[],[],[]]
try:
    a.lua('for i,n in ipairs{"grass","stone"} do track(n,{1,3}) end for i=0,1 do region("step",1+i*2,1.5+i*2,i+1) end matrix() settings("$track_$region_$regionnumber",8,3) C.load() ready()')
    a.js('var s=P.create("Snapshot");s.name="Quiet";return 1')
    print('-- the Master track of an event')
    EVENT='''C.row("Event","Event","Steps",{C.row("set:volume","Volume","-6"),C.row("set:overridingInputFormat","Overriding Input Format","1"),C.row("SpatialiserEffect","Spatializer",""),C.row("ThreeEQEffect","3-EQ","",{C.row("set:lowGain","Low","-3"),C.row("LFOModulator","LFO","High")}),
      C.row("LFOModulator","LFO","Volume",{C.row("set:rate","Rate","2")}),C.row("auto:volume","Volume Automation","Loudness"),C.row("link:output","Output Bus","Player",nil,"MixerGroup"),C.row("GroupTrack","Audio Track","$track",{C.row("set:volume","Volume","-2")})})'''
    want=[-6,1,['SpatialiserEffect','ThreeEQEffect'],['LFOModulator volume'],['volume Loudness']]
    rows(EVENT); check('rendered',[red(),render()],[{},FINE]); check('all of it is on the Master track, and the event is 3D',strips('Steps'),[want,EMPTY,True,'Player']); quiet('and')
    check('the tracks have their own',a.js('return E("Steps")[0].groupTracks.map(function(t){return t.mixerGroup.volume})'),[-2,-2])
    a.js(LOW%'Steps'+'hi.volume=-1;return 1'); a.lua('settle() find("Volume").v="-9" settle()'); check('a Volume that was changed in FMOD stays',[state(),render()],[['Steps same keeps Volume'],[{},{'Steps':['Volume']},{}]])
    print('-- Intensity'); INT='C.row("Event","Event","Duck",{C.row("ADSRModulator","AHDSR","Intensity"),C.row("GroupTrack","Audio Track","$track"),C.row("GroupTrack","Audio Track","Ducking",{C.row("SnapshotModule","Snapshot Instrument","Quiet",{C.row("ADSRModulator","AHDSR","Intensity",{C.row("set:attackTime","Attack","300")})})})})'
    who='var e=E("Duck")[0],s=e.groupTracks[2].modules[0],f=function(o){return o.modulators.map(function(x){return x.nameOfPropertyBeingModulated+" "+x.attackTime})};return [f(s),f(e.automatableProperties),e.groupTracks.map(function(t){return t.modules.map(function(m){return m.entity})})]'
    rows(INT); check('rendered',[red(),render()],[{},FINE]); good=a.js(who); check('each one moves its own, and the snapshot track has no sounds',[good[0],len(good[1]),good[2]],[['intensity 300'],1,[['MultiSound'],['MultiSound'],['SnapshotModule']]]); quiet('and')
    print('-- Seek Speed'); SEEK='C.row("Event","Event","Wind",{C.row("ParameterProxy","Parameter","Speed",{C.row("set:maximum","Maximum","10"),%s})})'
    speed=lambda: a.js('var p=E("Wind")[0].parameters[0].preset;return [p.velocity,p.modulators.map(function(x){return [x.entity,x.nameOfPropertyBeingModulated,x.speedAscending]})]')
    rows(SEEK%'C.row("set:velocity","Velocity","2")'); check('Velocity',[render(),speed()],[FINE,[2,[]]])
    rows(SEEK%'C.row("set:seekSpeed","Seek Speed","2")'); check('Seek Speed',[red(),render(),speed()],[{},FINE,[2,[['SeekModulator','cursorPosition',2]]]]); quiet('and')
    a.lua('find("Seek Speed").v="5" settle()'); check('another number',[x for x in state() if 'Seek' in x],['Speed up Seek Speed: 2 > 5']); render(); check('in FMOD',speed(),[2,[['SeekModulator','cursorPosition',5]]])
    a.js('P.deleteObject(E("Wind")[0].parameters[0].preset.modulators[0]);return 1'); a.lua('settle()'); check('removed in FMOD: it stays out',[state(),render()[1],speed()],[['Speed same keeps Seek Speed'],{'Wind':['Seek Speed']},[2,[]]])
    rows(SEEK%'C.row("set:seekSpeed","Seek Speed","fast")'); check('needs a number',red(),['Seek Speed: not a number'])
    rows(SEEK%'C.row("set:initialValue","Initial Value","1")'+',C.row("Event","Event","Curve",{C.row("auto:volume","Volume Automation","Timeline")})'); check('the Timeline is not a parameter',red(),['Volume Automation: no parameter']); check('and none was made',a.js('return M.ParameterPreset.findInstances().filter(function(x){return x.name==="Timeline"}).length'),0)
    print('-- instruments in a Scatterer Instrument'); SCAT='C.row("Event","Event","Birds",{C.row("GroupTrack","Audio Track","All",{C.row("SoundScatterer","Scatterer Instrument","birds",{C.row("SingleSound","Single Instrument","$track",{C.row("set:volume","Volume","-4")}),C.row("EventSound","Event Instrument","Steps")})})})'
    inside=lambda: a.js('return E("Birds")[0].groupTracks.map(function(t){return t.modules.map(function(m){return [m.entity,m.sound?m.sound.sounds.map(function(x){return x.entity+" "+x.volume+(x.audioFile?" "+x.audioFile.assetPath:"")+(x.audioTrack?" on a track":"")}):0]})})')
    rows(SCAT); check('rendered',[red(),render()],[{},FINE]); good=inside(); print(good); check('they are in its playlist',[len(good[0]),good[0][0][0],[x.split()[0] for x in good[0][0][1]]],[1,'SoundScatterer',['SingleSound']*4+['EventSound']]); quiet('and')
    print('-- files that did not change'); rows('C.row("Event","Event","Files",{C.row("GroupTrack","Audio Track","$track")})'); check('rendered',render(),FINE); a.js('return P.save()'); meta=a.proj.parent/'Metadata'/'AudioFile'
    for f in meta.glob('*.xml'): os.utime(f,(1e9,1e9))
    old=lambda: sum(f.stat().st_mtime<2e9 and f.stat().st_mtime<1.1e9 for f in meta.glob('*.xml')); n=old(); check('rendered again',render(),FINE); a.js('return P.save()'); check('FMOD did not write them again',(old(),n>=4),(n,True))
    a.lua('for i=0,2 do reaper.DeleteProjectMarkerByIndex(0,0) end region("step",1,1.5,1) region("step",3,3.7,2) matrix() C.changed() settle()'); check('rendered',render(),FINE); check('a longer file is read again',a.js('return M.AudioFile.findInstances().filter(function(x){return /grass_step/.test(x.assetPath)}).map(function(x){return +x.length.toFixed(2)}).sort()'),[.5,.7])
    check('bank build',a.build(),0)
finally: a.close(); done()
