"""Types in the boxes with real key presses and chooses from the lists. Real desktop, off-screen, without taking the focus. argv: version"""
import sys; from applab import *; from reaperlab import idle
if idle()<300 and '--now' not in sys.argv: sys.exit('Someone is using this PC. Try later, or add --now.')
a=App(sys.argv[1],'Keys',window=True); ENTER,ESC,TAB,DOWN,UP,END,BACK=0x0D,0x1B,0x09,0x28,0x26,0x23,0x08
PAUSE='local t=reaper.time_precise() wait(function() return reaper.time_precise()-t>%s end) '
rows=lambda: a.lua('local function f(l) local o={} for i,x in ipairs(l) do o[i]={W.rows[x.t].n,x.v,#x.rows>0 and f(x.rows) or 0} end return o end return f(C.rows)')
def shot(n,w=780,h=760): a.lua('WIDTH=%d HEIGHT=%d '%(w,h)+PAUSE%.6); a.shot('k_'+n)
def into(n): a.lua('U.close() KEYS=true U.focus(find("%s")) '%n+PAUSE%.4)
def add(q,*then,to=None,nth=1): a.lua('local at,k,i=nil,0,0 plan.each(C.rows,function(x) if W.rows[x.t].add then k=k+1 if W.rows[x.t].n=="%s" then i=i+1 if i==%d then at=k end end end end) KEYS=true if at then press("+",at) else press("+ Add") end '%(to,nth)+PAUSE%.4); a.keys(q); a.lua(PAUSE%1.3); a.keys(*then); a.lua(PAUSE%.3)
def listed(): return a.lua('return U.listed()')
try:
    a.js('''var w=P.workspace;function bus(n,up){var b=P.create("MixerGroup");b.name=n;b.output=up;return b}var sfx=bus("SFX",w.mixer.masterBus);bus("Footsteps",sfx);bus("UI",sfx);
      function ev(n,f){var e=P.create("Event");e.name=n;e.folder=f;e.addGroupTrack();return e}var f=P.create("EventFolder");f.name="Player";f.folder=w.masterEventFolder;ev("Footsteps",f);ev("Jump",f);ev("Click",w.masterEventFolder);
      var b=P.create("Bank");b.name="Player";b.folder=w.masterBankFolder;w.addGameParameter({name:"Speed",type:P.parameterType.User,min:0,max:10});w.addGameParameter({name:"Surface",type:P.parameterType.UserEnumeration,enumerationLabels:["grass","stone"]});return 1''')
    a.lua('for i,n in ipairs{"grass","stone","wood"} do track(n,{1,3,5}) end for i=0,2 do region("step",1+i*2,1.5+i*2,i+1) end matrix() settings("$track_$region_$regionnumber",8,3) C.load() ready()')
    a.lua('KEYS=true U.focus(C.folder) '+PAUSE%1.4); print(listed()); shot('folder'); a.keys('pl',ENTER); check('typed pl, chose the folder Player',a.lua('return C.folder.v'),'Player')
    into('Event'); a.lua(PAUSE%1.4); print(listed()); shot('event'); a.keys('fo'); print(listed()); shot('event_fo'); a.keys(ENTER); check('typed fo, chose Footsteps',rows()[0][1],'Footsteps'); check('and the list is closed',listed(),{})
    a.lua('settle()'); a.lua('press("+ Add") '+PAUSE%.4); a.keys('foot'); a.lua(PAUSE%1.4); shot('add_foot'); a.keys(ENTER); print(rows()); check('+ Add finds the bus by its name, and Enter makes a finished row',rows()[0][2],[['Output Bus','SFX/Footsteps',0]])
    add('time',ENTER); check('a Timeline has no box',rows()[0][2][-1],['Timeline','',0]); add('audio tr',ENTER,to='Timeline'); a.lua(PAUSE%.4); print(listed()); track=lambda: rows()[0][2][-1][2][0]; check('a new track has $track',track()[:2],['Audio Track','$track']); a.keys(END,'-7'); print(listed()); shot('mixed'); check('the text goes on after the wildcard',track()[1],'$track-7'); check('and the list says what it gives',[x[:2] for x in listed() if x[0]=='='],[['=','grass-7'],['=','stone-7'],['=','wood-7']])
    a.keys(ESC); a.lua(PAUSE%.3); print('after Escape',track(),listed())
    into('Audio Track'); a.keys(END,*[BACK]*9,'Step-$t'); print(listed()); shot('partial'); a.keys(ENTER); check('Step-$t and Enter',track()[1],'Step-$track'); into('Audio Track'); a.keys(END,*[BACK]*12,'$tr',ENTER); check('and back to $track',track()[1],'$track')
    add('multi',ENTER,to='Audio Track'); row=lambda: track()[2][0][2][-1]; check('an instrument needs no name',(track()[2],listed()),([['Multi Instrument','',0]],{}))
    add('surf',to='Multi Instrument'); shot('add_surface'); a.keys(ENTER); a.lua(PAUSE%.6); print(track(),listed()); shot('condition'); check('found Surface: its condition, and the text goes on',row()[:2],['Parameter Condition','Surface = ']); a.keys('st'); print(listed()); shot('condition_st'); a.keys(ENTER); check('chose a label',row()[1],'Surface = stone')
    into('Parameter Condition'); a.keys(END,BACK,BACK,BACK,BACK,BACK,'$tr',ENTER); a.lua('settle()'); check('the wildcard behind the =',row()[1],'Surface = $track'); shot('condition_done')
    into('Parameter Condition'); a.keys(END,*[BACK]*6,'$foo'); a.lua('settle()'); print(listed()); check('a wildcard that is none, explained in the list',listed(),[['!','REAPER has no $foo.']]); shot('red'); a.keys(*[BACK]*4,'$track',ENTER); a.lua('settle()'); check('fixed',row()[1],'Surface = $track')
    add('posi',ENTER,to='Multi Instrument'); a.lua(PAUSE%.4); print(listed()); shot('number'); a.keys(END,*[BACK]*9,'0.25'); print(listed()); a.keys(ENTER); check('a number',row()[:2],['Position','0.25'])
    add('loop',ENTER,to='Multi Instrument'); a.lua(PAUSE%.4); print(listed()); shot('onoff'); a.keys(DOWN,DOWN,ENTER); check('on or off with the arrow',row(),['Loop','off',0])
    add('surf',ENTER); check('+ Add makes a sheet for the same parameter',rows()[0][2][-1][:2],['Parameter Sheet','Surface']); add('audio tr',ENTER,to='Parameter Sheet'); add('single',ENTER,to='Audio Track',nth=2); a.lua(PAUSE%.6); print(listed()); shot('place'); a.keys('$tr',ENTER); a.lua('settle()'); check('its instrument asks for the place, with the labels',rows()[0][2][-1][2][0][2],[['Single Instrument','',[['Position','$track',0]]]]); shot('placed',780,900); a.lua('table.remove(C.rows[1].rows) C.changed()')
    add('bank',ENTER); a.lua(PAUSE%1.4); print(listed()); check('banks are in the project, not in the event',listed()[0],['#','Banks in FMOD']); a.keys('Amb'); print(listed()); shot('bank_new'); a.keys(ENTER); a.lua('settle()'); check('a new bank',rows()[0][2][-1][:2],['Bank','Amb']); shot('all'); shot('narrow',480,900)
    print('problems',a.lua('return C.look.problems')); print(a.lua('return render()',120)); a.lua('settle()'); shot('rendered',780,900); check('nothing has changed',a.lua('return C.expect()'),'No changes')
except Exception as e: print('!!',str(e)[:1500]); a.shot('k_fail'); check('ran',False)
finally: a.close(); done()
