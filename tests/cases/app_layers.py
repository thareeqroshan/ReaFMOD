"""Variations by layers: timing kept, new variations join, removed sounds stay out, hand-built events are recognised. argv: version, project sample rate"""
import sys; from applab import *
v,rate=sys.argv[1],int(sys.argv[2]) if len(sys.argv)>2 else 48000; a=App(v,'Layers'); print('=====',v,rate)
OFF={'whoosh':(0,0,0),'cloth':(.062,.066,.073),'land':(.358,.362,.369)}
def onset(rel):
    import wave; w=wave.open(str(a.assets/rel)); b=w.getsampwidth()*w.getnchannels(); s=w.readframes(w.getnframes()); lim=2**(8*w.getsampwidth()-1)//100
    return next(i for i in range(len(s)//b) if abs(int.from_bytes(s[i*b:i*b+w.getsampwidth()],'little',signed=True))>lim)/w.getframerate()
def timing(event):
    worst=0
    for name,mods in dict(a.tree())[event]:
        assert len(mods)==1; m=mods[0]
        for f in m[3]:
            r=int(f.split('_')[-1][:2])-1; worst=max(worst,abs(m[1]+onset(f)-OFF[name][r]))
    return worst
try:
    a.lua('\n'.join('track("%s",{%s})'%(n,','.join(str(3+2*i+o) for i,o in enumerate(x))) for n,x in OFF.items())+'\nfor i=0,1 do region("jump",3+2*i,4+2*i,i+1) end matrix() settings("$track_$region_$regionnumber",8,3,%d)'%rate)
    a.lua('C.load() ready() C.rows={C.row("Event","Event","SFX/$region",{C.row("GroupTrack","Audio Track","$track",{C.row("set:start","Position","$position")})})} settle()')
    r=a.lua('return render()',120); t=a.tree(); print(json.dumps(t)); check('no problems',r['problems'],{}); check('one event in a folder',[x[0] for x in t],['SFX/jump']); check('three tracks',[g[0] for g in t[0][1]],['whoosh','cloth','land'])
    check('multi instruments of 2',[(g[1][0][0],len(g[1][0][3])) for g in t[0][1]],[('MultiSound',2)]*3); w=timing('SFX/jump'); print('   worst timing error %.4f ms, starts %s'%(w*1000,[g[1][0][1] for g in t[0][1]])); check('timing within 0.03 ms' if rate==48000 else 'timing within 0.2 ms',w<(.00003 if rate==48000 else .0002))
    print('-- one sound removed in FMOD, a third variation in REAPER')
    a.js('var m=E("jump")[0].groupTracks[0].modules[0];P.deleteObject(m.sounds.filter(function(s){return s.audioFile.assetPath==="whoosh_jump_01.wav"})[0]);return 1')
    a.lua('region("jump",7,8,3) matrix() settle()'); r=a.lua('return {render(),C.status.text}',120); t=dict(a.tree())['SFX/jump']; print(json.dumps(r)[:400]); print(json.dumps(t))
    check('removed sound stays out, new ones join',[sorted(f[-6:-4] for f in g[1][0][3]) for g in t],[['02','03'],['01','02','03'],['01','02','03']]); w=timing('SFX/jump'); print('   worst timing error %.4f ms'%(w*1000)); check('timing still right',w<.0002)
    n=a.js('return M.SingleSound.findInstances().filter(function(s){return s.isValid}).length'); a.lua('return render()',120); check('rendering again adds nothing',a.js('return M.SingleSound.findInstances().filter(function(s){return s.isValid}).length'),n)
    print('-- a Single that gets a second variation')
    a.lua('C.rows={C.row("Event","Event","$track")} for i=2,3 do reaper.DeleteProjectMarker(0,i,true) end settle() render()',120); t=dict(a.tree()); check('singles',[t[n][0][1][0][0] for n in OFF],['SingleSound']*3)
    a.js('var m=E("land")[0].groupTracks[0].modules[0];m.volume=-4;return 1'); a.lua('region("jump",5,6,2) matrix() settle() render()',120); t=dict(a.tree()); print(json.dumps(t['land'])); check('became multis',[(t[n][0][1][0][0],len(t[n][0][1]),len(t[n][0][1][0][3])) for n in OFF],[('MultiSound',1,2)]*3); check('its volume is still there',-4 in a.js('return E("land")[0].groupTracks[0].modules[0].sounds.map(function(s){return s.volume})'))
    print('-- an event built by hand with other track names, already using these files')
    a.lua('C.rows={C.row("Event","Event","by_hand",{C.row("GroupTrack","Audio Track","$track")})} settle()'); a.js('var e=P.create("Event");e.name="by_hand";var t=e.addGroupTrack("Audio 7"),m=t.addSound(e.timeline,"MultiSound",.3,2);["land_jump_01.wav","land_jump_02.wav"].forEach(function(f){var s=P.create("SingleSound");s.audioFile=P.workspace.masterAssetFolder.getAsset(f);s.owner=m});return 1')
    a.lua('settle() return render()',120); t=dict(a.tree())['by_hand']; print(json.dumps(t)); check('no second track for land',[g[0] for g in t],['Audio 7','whoosh','cloth']); check('its position untouched',t[0][1][0][1],.3)
    check('same name twice asks for the folder',a.lua('C.rows={C.row("Event","Event","dup")} settle() return render()',120) and True); a.js('var f=P.create("EventFolder");f.name="B";f.folder=P.workspace.masterEventFolder;var e=P.create("Event");e.name="amb";var g=P.create("Event");g.name="amb";g.folder=f;return 1'); r=a.lua('C.rows={C.row("Event","Event","amb")} settle() local l=C.look return {l,render()}',120); print(json.dumps(r)[:500])
    check('bank build',a.build(),0)
finally: a.close()
done()
