"""Two events use the same labeled parameter. Whatever one of them asks for, the labels keep their numbers, because the other event and the game count on them. argv: version"""
import sys; from applab import *; a=App(sys.argv[1],'Shared'); print('=====',sys.argv[1])
def event(name,*labels): return 'C.row("Event","%s",{%s})'%(name,','.join('C.row("GroupTrack","%s",{C.row("only","*_%s"),C.row("condition","Surface = %s")})'%(x,x,x) for x in labels))
def surface(): return a.js('var p=M.ParameterPreset.findInstances()[0].parameter;return [p.enumerationLabels.join(" "),p.maximum]')
def plays(name): return a.js('var L=M.ParameterPreset.findInstances()[0].parameter.enumerationLabels;return E("%s")[0].groupTracks.map(function(g){return g.mixerGroup.name+"="+L[g.modules[0].triggerConditions[0].minimum]}).join(" ")'%name)
def render(rows): a.lua('C.rows=%s C.changed() settle()'%rows); r=a.lua('return render()',120); return r['problems'],r['byHand']
SAME='grass=grass stone=stone wood=wood'
try:
    a.lua('track("steps",{3,5,8}) for i,x in ipairs{{"grass",3,3.5},{"stone",5,5.5},{"wood",8,8.5}} do region(x[1],x[2],x[3],i) end matrix() settings("step_$region",8,3) C.load() ready()')
    a.lua('ONE={%s} TWO={%s}'%(event('Footsteps','grass','stone','wood'),event('Landings','stone','wood','grass'))); render('ONE'); check('the first event makes the labels',surface(),['grass stone wood',3])
    check('another event with another order',render('TWO'),({},{})); check('the labels keep their numbers',surface(),['grass stone wood',3]); check('the first event still plays the right sounds',plays('Footsteps'),SAME); check('and so does the second',plays('Landings'),'stone=stone wood=wood grass=grass')
    check('the first event again: nothing was changed by hand',render('ONE'),({},{}))
    a.lua('region("snow",11,11.5,4) reaper.SetMediaItemInfo_Value(reaper.AddMediaItemToTrack(reaper.GetTrack(0,0)),"D_POSITION",11) matrix() local id=TWO[1].id TWO={%s} TWO[1].id=id'%event('Landings','snow','grass','wood')); render('TWO'); check('a new label goes to the end, one that is no longer in the row stays',surface(),['grass stone wood snow',4]); check('the first event still plays the right sounds',plays('Footsteps'),SAME)
    a.js('M.ParameterPreset.findInstances()[0].parameter.enumerationLabels=["grass","rock","wood","snow"];return 1'); p,h=render('ONE')
    check('a label renamed in FMOD does not come back',surface(),['grass rock wood snow',4]); check('and that is said, once',[list(h.values()),p],[[['Labels']],{}]); check('its condition still plays the same sound',plays('Footsteps'),'grass=grass stone=rock wood=wood'); render('ONE'); check('also the next time',surface(),['grass rock wood snow',4])
finally: a.close(); done()
