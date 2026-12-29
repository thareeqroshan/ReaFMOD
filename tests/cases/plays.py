"""Plays events in FMOD Studio and checks which sound comes out for every value of a parameter. The three sounds have different lengths, so the time an event plays tells them apart. Invisible desktop, no sound. argv: version"""
import sys, applab; from applab import *; from reaperlab import StudioGUI
def studio(version,project,wait): # playing needs the real window, on the desktop nobody sees
    p=StudioGUI(version,project); t0=time.time()
    while not owner_ok(p.pid) and time.time()-t0<wait+30: no_crash_reports(p.pid); time.sleep(.25)
    no_crash_reports(p.pid); time.sleep(3); return p,time.time()-t0
applab.launch=studio; a=App(sys.argv[1],'Plays'); print('=====',sys.argv[1])
SOUNDS=('grass','stone','wood')
def heard(event,values,sheet=False): # on a parameter sheet the length is the place
    a.js('var e=E("%s")[0];e.mixerInput.volume=-80;e.groupTracks.forEach(function(t){t.modules.forEach(function(m){m.isAsync=true;%s})});studio.window.navigateTo(e);return 1'%(event,'' if sheet else 'm.length=.1')); time.sleep(1.5); out=[]
    for v in values:
        a.js('var e=E("%s")[0];e.stopImmediate();e.parameters[0].setCursorPosition(%s);e.timeline.setCursorPosition(0);return 1'%(event,v)); time.sleep(.6); a.js('E("%s")[0].play();return 1'%event); t=time.time(); time.sleep(.3)
        while a.js('return E("%s")[0].isPlaying()'%event) and time.time()-t<6: time.sleep(.03)
        s=time.time()-t; out.append('nothing' if s<.42 else SOUNDS[0] if s<1 else SOUNDS[1] if s<2 else SOUNDS[2] if s<3.1 else SOUNDS[-1] if s<4 else 'more than one: %.1f s'%s)
    return out
def render(): r=a.lua('return render()',120); check('no problems',r['problems'],{})
def range_(event): return a.js('var p=E("%s")[0].parameters[0].preset;return [p.minimum,p.maximum]'%event)
try:
    a.lua('track("steps",{3,5,8}) for i,x in ipairs{{"grass",3,3.5},{"stone",5,6.5},{"wood",8,10.5}} do region(x[1],x[2],x[3],i) end matrix() settings("step_$region",8,3) C.load() ready()')
    rows=lambda event,parameter,condition,first=False: '''C.row("Event","Event","%s",{%sC.row("GroupTrack","Audio Track","$region",{C.row("MultiSound","Multi Instrument","$region",{C.row("ParameterCondition","Parameter Condition","%s")})})%s})'''%(event,parameter+',' if first else '',condition,'' if first else ','+parameter)
    a.lua('C.rows={%s} settle()'%','.join([
        rows('Labels','C.row("ParameterProxy","Parameter","Surface",{C.row("set:enumerationLabels","Labels","grass, stone, wood")})','Surface = $region',True),
        rows('Later','C.row("ParameterProxy","Parameter","Ground",{C.row("set:enumerationLabels","Labels","grass, stone, wood")})','Ground = $region'),
        rows('Steps','C.row("ParameterProxy","Parameter","Level",{C.row("set:parameterType","Parameter Type","1")})','Level = $regionnumber',True),
        rows('Range','C.row("ParameterProxy","Parameter","Step",{C.row("set:maximum","Maximum","3"),C.row("set:parameterType","Parameter Type","1")})','Step = $regionnumber',True),
        rows('Smooth','C.row("ParameterProxy","Parameter","Speed",{C.row("set:maximum","Maximum","3")})','Speed = $regionnumber',True)])); render()
    check('labels: every one plays its own sound',heard('Labels',(0,1,2)),list(SOUNDS))
    check('labels, with the Parameter row last',heard('Later',(0,1,2)),list(SOUNDS))
    check('stepped: every step plays its own sound',heard('Steps',(1,2,3)),list(SOUNDS))
    check('stepped, with a Maximum',heard('Range',(1,2,3)),list(SOUNDS))
    check('continuous',heard('Smooth',(1,2,3)),list(SOUNDS)); check('a continuous maximum stays as typed',range_('Smooth'),[0,3])
    print('-- on a parameter sheet'); keep=a.lua('KEEP=C.rows C.rows={C.row("Event","Event","Sheet",{C.row("link:parameter","Parameter Sheet","Floor = $region",nil,"Parameter")}),C.row("Event","Event","Numbers",{C.row("link:parameter","Parameter Sheet","Number = $regionnumber",nil,"Parameter")})} settle()'); render()
    check('labels: every space plays its own sound',heard('Sheet',(0,1,2),True),list(SOUNDS)); check('numbers',heard('Numbers',(1.5,2.5,3.5),True),list(SOUNDS)); a.lua('C.rows=KEEP settle()')
    print('-- a project from ReaFMOD 0.2.0, where the last label was out of range')
    a.js('E("Labels")[0].parameters[0].preset.maximum=2;E("Steps")[0].parameters[0].preset.maximum=3;return 1'); check('the last label plays the one before',heard('Labels',(2,)),['stone'])
    render(); check('rendering again repairs it',[heard('Labels',(0,1,2)),heard('Steps',(1,2,3))],[list(SOUNDS)]*2); check('ranges',[range_('Labels'),range_('Steps')],[[0,3],[0,4]])
    print('-- a new surface: its region in REAPER, its name in Labels, and Render to FMOD')
    a.lua('local T=reaper.GetTrack(0,0) local it=reaper.AddMediaItemToTrack(T) reaper.SetMediaItemTake_Source(reaper.AddTakeToMediaItem(it),reaper.PCM_Source_CreateFromFile(WAV.."s.wav")) reaper.SetMediaItemInfo_Value(it,"D_POSITION",12) reaper.SetMediaItemInfo_Value(it,"D_LENGTH",.25) region("snow",12,15.5,4) matrix() find("Labels",C.rows[1].rows).v="grass, stone, wood, snow" C.rows={C.rows[1]} C.changed() settle()')
    before=a.js('return E("Labels")[0].groupTracks.map(function(g){return g.id})'); render()
    check('one more track, the others are the same ones',a.js('return E("Labels")[0].groupTracks.map(function(g){return [g.mixerGroup.name,%s.indexOf(g.id)]})'%json.dumps(before)),[['grass',0],['stone',1],['wood',2],['snow',-1]]); check('range',range_('Labels'),[0,4])
    SOUNDS+=('snow',); check('every surface plays its own sound',heard('Labels',(0,1,2,3)),list(SOUNDS))
finally: a.close(); done()
