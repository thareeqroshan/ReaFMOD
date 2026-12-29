"""Everything + Add offers can really be made, in every kind of row. argv: version"""
import sys; from applab import *
v=sys.argv[1]; a=App(v,'Menu'); n=0; total=0; bad={}
WRAP={'':[], 'Event':[],'GroupTrack':['GroupTrack'],'ReturnTrack':['ReturnTrack'],'MultiSound':['GroupTrack','MultiSound'],'SingleSound':['GroupTrack','SingleSound'],'SoundScatterer':['GroupTrack','SoundScatterer'],'ProgrammerSound':['GroupTrack','ProgrammerSound'],'EventSound':['GroupTrack','EventSound'],
 'LoopRegion':['LoopRegion'],'NamedMarker':['NamedMarker'],'TransitionRegion':['TransitionRegion'],'TempoMarker':['TempoMarker'],'ParameterProxy':['ParameterProxy'],'ThreeEQEffect':['ThreeEQEffect'],'MixerSend':['MixerSend'],'LFOModulator':['GroupTrack','MultiSound','LFOModulator'],'Snapshot':[],'MixerGroup':[],'MixerReturn':[],'MixerVCA':[],'ParameterPreset':[]}
AIM={'LFOModulator':'Volume','ADSRModulator':'Volume','RandomizerModulator':'Volume','AutopitchModulator':'Volume','SeekModulator':'Volume','SidechainModulator':'Volume','SpectralSidechainModulator':'Volume','EventSound':'Target','SnapshotModule':'Snap','MixerSend':'Verb','ProxyEffect':'Loc','PluginEffect':'Resonance Audio Source','PluginSound':'AudioGaming AudioWind'}
def fm(name,job):
    s=json.dumps(job); slot=a.lua('return C.bridge.name'); a.js('delete %s.buf.test;return 1'%slot)
    for i in range(0,len(s),12000): a.js('%s.put("test",%d,%s);return 1'%(slot,i//12000,json.dumps(s[i:i+12000])))
    return json.loads(a.c.call('return %s.call("%s","test")'%(slot,name),60))
def make(host,child=None,setting=None):
    global n
    n+=1; root={'k':'r%d'%n,'t':host if not WRAP[host] else 'Event','n':'T%d'%n,'in':[{'k':'r%d/d'%n,'t':'NamedMarker','n':'Dest'}] if setting and setting['v']=='Dest' else [],'set':[]}; at=root
    for t in WRAP[host]: x={'k':at['k']+'/'+t,'t':t,'n':AIM.get(t,t),'in':[],'set':[]}; at['in'].append(x); at=x
    if setting: at['set'].append(setting)
    else: at['in'].append(dict(child,k=at['k']+'/x'))
    r=fm('build',{'project':proj,'nodes':[root],'mem':{}}); made=setting or at['k']+'/x' in r['mem']; return list(r['problems']) or (None if made else ['not made'])
try:
    a.lua('C.load() ready()'); proj=a.js('return P.filePath')
    a.js('["Loc"].forEach(function(n){var g=P.create("MixerGroup");g.name=n;g.output=P.workspace.mixer.masterBus;var t=P.create("Tag");t.name=n;t.folder=P.workspace.masterTagFolder;var r=P.create("MixerReturn");r.name="Verb";r.output=P.workspace.mixer.masterBus});var e=P.create("Event");e.name="Target";var s=P.create("Snapshot");s.name="Snap";var p=P.create("EffectPreset");p.name="Loc";p.effect=P.create("ThreeEQEffect");p.folder=P.workspace.masterEffectPresetFolder;P.importAudioFile("%s");return p.isValid'%str(WORK/'s.wav').replace('\\','/'))
    for host in WRAP:
        items=a.lua('local t=%s wait(function() return C.ask_menu(t) and C.menu(t) end) local w=require "words" local k=C.types[t] or {} local kind=t=="" and "root" or t=="Event" and "Event" or k.track and "track" or k.inst and "inst" or k.logic and "logic" or "other" return {w.menu(t,kind,C.menu(t)),C.menu(t).set}'%json.dumps(host))
        if not isinstance(items[0],list): items[0]=[]
        info={s[0]:s for s in (items[1] or [])}; print('%-16s %d: %s'%(host or '(top)',len(items[0]),', '.join(x['n'] for x in items[0]) if '-v' in sys.argv else ''),flush=True)
        for it in items[0]:
            t=it['t']; kind,_,key=t.partition(':'); total+=1; now=(host,t)
            if t=='only' or (key=='start' and key not in info) or t in ('ParameterCondition','link:parameter') and host in ('Event','GroupTrack'): continue # plan.lua gives these to the instruments
            if host=='Snapshot' and AIM.get(t)=='Volume': r=make(host,{'t':t,'n':'snapshotIntensity','l':it['n']})
            elif key=='destination': r=make(host,setting={'k':key,'v':'Dest','l':it['n'],'link':it['to']})
            elif kind=='set': r=make(host,setting={'k':key,'v':info[key][2] or ('Grass, Stone' if 'List' in info[key][1] else '1'),'l':it['n']})
            elif kind=='link':
                names=fm('choices',{'type':it['to']}); r=make(host,setting={'k':key,'v':names[0]['n'],'l':it['n'],'link':it['to']}) if names else ['nothing to choose: '+it['to']]
            elif kind=='auto': r=make(host,{'t':t,'n':'Auto','l':it['n']})
            elif host=='': q=fm('build',{'project':proj,'nodes':[{'k':'q'+t,'t':t,'n':'Top '+t}],'mem':{}}); r=list(q['problems']) or (None if 'q'+t in q['mem'] else ['not made'])
            else: r=make(host,{'t':t,'n':AIM.get(t) or ('Surface = 1' if t.endswith('Condition') else 'X'),'l':it['n']})
            if r: bad.setdefault(host or '(top)',[]).append('%s [%s %s]: %s'%(it['n'],t,' '.join(info.get(key,['','',''])[1:3]),str(r[0])[:170]))
    print(total,'offered,',sum(len(x) for x in bad.values()),'could not be made')
    for k,x in bad.items(): print('  ',k,*x,sep='\n       ')
    print('events, not valid:',a.js('var e=M.Event.findInstances();return [e.length,e.filter(function(x){return !x.isValid}).length]')); check('bank build',a.build(),0); check('everything offered can be made',sum(len(x) for x in bad.values()),0)
except OSError: print('FMOD CRASHED at',now,'exit',a.fmod.wait(10)); raise SystemExit(1)
finally: a.close(); done()
