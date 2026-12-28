"""Does every tutorial in docs/ step by step in the real window, compares the rows with the ones printed there, checks the result in FMOD and takes the pictures.
Real desktop, behind the other windows. argv: version [tutorials] [--pictures: write docs/images/tutorials] [--hidden: no window, the rows come straight from the + Add lists]"""
import sys, re, shutil; from applab import *; from reaperlab import idle, capture, picture
HIDDEN='--hidden' in sys.argv
if idle()<300 and not HIDDEN and '--now' not in sys.argv: sys.exit('Someone is using this PC. Try later, or add --now.')
v=sys.argv[1]; REPO=LAB.parent; PICS=(REPO/'docs/images/tutorials') if '--pictures' in sys.argv else LAB/'out/tutorials'; PICS.mkdir(parents=True,exist_ok=True)
only=[x for x in sys.argv[2:] if not x.startswith('--')]
HELP=r'''
PAUSE=function(s) local t=reaper.time_precise() wait(function() return reaper.time_precise()-t>(s or .5) end) end
local function walk(rows,fn,level) for _,x in ipairs(rows) do fn(x,level or 0) walk(x.rows,fn,(level or 0)+1) end end
local function setting(x) return x.t=="only" or x.t:find("^%a+:")~=nil end
local function row(n,nth) local r,i=nil,0 walk(C.rows,function(x) if x.n==n then i=i+1 if i==(nth or 1) then r=x end end end) return r or error("no row "..n) end
function add(n,v,to,nth) -- + Add, or the + of a row; then search, choose, type
 if to then local r,k=row(to,nth),0 local at walk(C.rows,function(x) if not setting(x) then k=k+1 if x==r then at=k end end end) press("+",at) else press("+ Add") end
 wait(function() local ok=false C.ask_menu("") return C.menu("") end) PAUSE(.3) fill("search",n) PAUSE(.2) press(n) PAUSE(.3)
 local new local last=0 walk(C.rows,function(x) if tonumber(x.id)>last then last=tonumber(x.id) new=x end end) local shown=new.n:gsub("^New ","") if v and new.v~=v then box(new,v) end end
function box(x,v) if type(x)=="string" then x=row(x) end local k,at=0,nil walk(C.rows,function(y) if y.v==x.v then k=k+1 if y==x then at=k end end end) fill(x.v,v,at) PAUSE(.3) end
function place(v) fill("Event Folder",v) PAUSE(.3) end
function dump() local o={} if C.folder.v~="" then o[1]=("%-28s%s"):format("Event Folder",C.folder.v) end walk(C.rows,function(x,l) o[#o+1]=("%s%s%s"):format(("  "):rep(l),x.n..(" "):rep(28-2*l-#x.n),x.v) end) return table.concat(o,"\n") end
function go() settle() press("Render to FMOD") wait(function() return C.status and not C.busy end,90) PAUSE(1.5) return C.status.text end
'''
HELP2=r'''
local words=require "words" local function kind(t) local k=C.types[t] or {} return t=="Event" and "Event" or k.track and "track" or k.inst and "inst" or k.logic and "logic" or "other" end
local function menu(t) wait(function() return C.ask_menu(t) end) return C.menu(t) end
local function find(n,nth) local r,i=nil,0 local function w(l) for _,x in ipairs(l) do if x.n==n then i=i+1 if i==(nth or 1) then r=x end end w(x.rows) end end w(C.rows) return r or error("no row "..n) end
function add(n,v,to,nth) local e for _,x in ipairs(C.rows) do if x.t=="Event" then e=x end end local target=to and find(to,nth) or e local list,m=target.rows,nil
 for _,x in ipairs(words.menu(target.t,kind(target.t),menu(target.t))) do if x.n==n then m=x end end
 if not m and not to then for _,x in ipairs(words.menu("","root",menu(""))) do if x.n==n or "New "..x.n==n then m=x list=C.rows end end end
 if not m then error("+ Add has no "..n.." in "..(target.n or "")) end
 local name=words.name(m.t) list[#list+1]=C.row(m.t,name,v or words.start[m.t] or (m.t:find("^%a+:") and "" or name),nil,m.to) C.changed() end
function box(x,v) if type(x)=="string" then x=find(x) end x.v=v C.changed() end
function place(v) C.folder.v=v C.changed() end
function go() settle() return render() and C.status.text end
'''
def doc(name): # the rows a page prints: the first block after "Your rows"
    t=(REPO/'docs'/(name+'.md')); m=t.exists() and re.search(r'Your rows.*?```\w*\n(.*?)\n```',t.read_text(encoding='utf-8'),re.S); return m[1] if m else None
def start(folder,studio=(1100,860)):
    a=App(v,folder,window=not HIDDEN,studio=not HIDDEN and studio); shutil.copytree(REPO/'examples'/folder,WORK/folder); a.lua(HELP+(HELP2 if HIDDEN else '')); a.lua('reaper.Main_openProject("noprompt:%s") PAUSE(1.5) ready() settle()'%str(WORK/folder/(folder+'.RPP')).replace('\\','/')); return a
def session(a,name,to):
    if HIDDEN: return
    a.lua('reaper.SetEditCurPos(0,true,false) if reaper.GetToggleCommandState(40078)==1 then reaper.Main_OnCommand(40078,0) end for i=0,reaper.CountTracks(0)-1 do reaper.SetMediaTrackInfo_Value(reaper.GetTrack(0,i),"I_HEIGHTOVERRIDE",64) end reaper.TrackList_AdjustWindows(false) reaper.GetSet_ArrangeView2(0,true,0,0,-.05,%s) PAUSE(.6)'%to); picture(a.reaper,PICS/(name+'.png'))
def win(a,name,h,popup=False):
    if HIDDEN: return
    a.lua('HEIGHT=%d PAUSE(.9)'%h); capture(a.reaper.pid,'ReaFMOD',str(PICS/(name+'.png')))
def fmod(a,name,body):
    if HIDDEN: return
    a.js('var o=(function(){%s})();studio.window.navigateTo(o);return 1'%body); time.sleep(1.5); a.fmod.park(); time.sleep(1); capture(a.fmod.pid,'',str(PICS/(name+'.png')),any_title=True)
def rows(a,name): got=a.lua('return dump()'); print(got); check('rows are the ones in the tutorial',got,doc(name)); return got
def tutorial(f):
    if only and f.__name__ not in only: return
    print('=====',f.__name__); a=None
    try: a=start(f.__doc__); f(a); check('bank build',a.build(),0)
    except Exception as e: check(f.__name__+' ran',repr(e)[:900])
    finally: a and a.close()
def events(a): return a.js('return M.Event.findInstances().filter(function(e){return e.isValid}).map(function(e){return e.getPath().slice(7)}).sort()')

def variations(a):
    """Footsteps"""
    session(a,'footsteps-session',3.6); check('starts with one event per file',a.lua('return {dump(),C.rows[1].count}'),['Event                       footstep_$region_$regionnumber',12]); win(a,'variations-1',640)
    a.lua('place("Footsteps") box("Event","$region")'); a.lua('settle()'); rows(a,'variations'); win(a,'variations-2',520); print(a.lua('return go()'))
    check('three events with four sounds each',[(x[0],[(m[0],len(m[3])) for m in x[1][0][1]]) for x in a.tree()],[('Footsteps/'+s,[('MultiSound',4)]) for s in ('grass','stone','wood')]); fmod(a,'variations-3','return E("grass")[0].groupTracks[0].modules[0]')
def layers(a):
    """Jump"""
    session(a,'jump-session',5.6); a.lua('place("Player") box("Event","$region")'); a.lua('settle()'); win(a,'layers-1',420); HIDDEN or a.lua('press("+ Add")'); win(a,'layers-add',560); a.lua('%s'%('add("Audio Track")' if HIDDEN else 'press("Audio Track") PAUSE(.3)')); a.lua('settle()'); win(a,'layers-2',520); a.lua('add("Position")'); a.lua('settle()'); rows(a,'layers'); win(a,'layers-3',560); print(a.lua('return go()'))
    t=a.tree(); check('one event, three tracks at their own times',[(x[0],[(g[0],g[1][0][0],round(g[1][0][1],2),len(g[1][0][3])) for g in x[1]]) for x in t],[('Player/jump',[('whoosh','MultiSound',0,3),('cloth','MultiSound',.05,3),('land','MultiSound',.52,3)])]); print(t); fmod(a,'layers-4','return E("jump")[0]')
    print('-- rendering again'); a.js('var e=E("jump")[0];e.name="hero_jump";e.groupTracks[0].mixerGroup.volume=-6;e.groupTracks[2].modules[0].start=.6;return 1'); a.lua('local it=reaper.GetTrackMediaItem(reaper.GetTrack(0,1),0) reaper.SetMediaItemInfo_Value(it,"D_VOL",.5) reaper.SetMediaItemInfo_Value(it,"D_POSITION",.08) reaper.UpdateArrange()'); print(a.lua('return go()')); win(a,'again-1',560)
    q=a.js('var e=E("hero_jump")[0];return [e.groupTracks[0].mixerGroup.volume,+e.groupTracks[2].modules[0].start.toFixed(3),E("jump").length,+e.groupTracks[1].modules[0].start.toFixed(3)]'); check('name, volume and moved instrument are kept, the cloth followed REAPER',q,[-6,.6,0,.062]); check('says so',a.lua('return C.status.text'),'1 event updated. Kept 1 change you made in FMOD. Save the project in FMOD to keep it.')
def surfaces(a):
    """Footsteps"""
    a.lua('place("Player") box("Event","Footsteps") add("Parameter","Surface")'); a.lua('add("Labels","grass, stone, wood","Parameter")'); a.lua('settle()'); win(a,'surfaces-1',560); a.lua('add("Audio Track","$region") add("Multi Instrument","$region","Audio Track")'); a.lua('add("Parameter Condition","Surface = $region","Multi Instrument")'); a.lua('settle()'); rows(a,'surfaces'); win(a,'surfaces-2',700); print(a.lua('return go()'))
    q=a.js('var e=E("Footsteps")[0],p=e.parameters[0].preset;return [p.presetOwner.name,p.enumerationLabels,e.groupTracks.map(function(g){var m=g.modules[0],c=m.triggerConditions[0];return [g.mixerGroup.name,m.sounds.length,c.minimum,c.maximum]})]'); print(q); check('one track per surface, each with its condition',q,['Surface',['grass','stone','wood'],[['grass',4,0,0],['stone',4,1,1],['wood',4,2,2]]]); fmod(a,'surfaces-3','return E("Footsteps")[0].groupTracks[1].modules[0]')
def music(a):
    """Music"""
    session(a,'music-session',12.4); a.lua('place("Music") box("Event","Level") add("Audio Track")'); a.lua('add("Loop Region")'); a.lua('settle()'); win(a,'music-1',640); a.lua('add("Parameter","Section") add("Labels","Calm, Tense, Battle","Parameter")'); a.lua('add("Parameter Condition","Section = $region","Loop Region")'); a.lua('add("Destination Marker")'); a.lua('add("Volume Automation","$track_Volume","Audio Track")'); a.lua('settle()'); rows(a,'music'); win(a,'music-2',760); print(a.lua('return go()'))
    q=a.js('var e=E("Level")[0],m=e.timeline.markers;return [e.groupTracks.map(function(g){return [g.mixerGroup.name,g.modules[0].length,g.mixerGroup.automators.length]}),m.filter(function(x){return x.entity=="LoopRegion"}).map(function(x){var c=x.triggerConditions[0];return [x.name,x.position,x.length,c.minimum,c.maximum]}).sort(function(a,b){return a[1]-b[1]}),m.filter(function(x){return x.entity=="NamedMarker"}).map(function(x){return [x.name,x.position]}).sort(function(a,b){return a[1]-b[1]}),e.parameters.map(function(p){return p.preset.presetOwner.name})]'); print(q); check('markers do not cover the loop regions',a.js('return E("Level")[0].markerTracks.map(function(t){return t.markers.map(function(m){return m.name}).sort()})'),[['Battle','Calm','Tense'],['Build','Drop','Start']])
    check('tracks, loops, markers and parameters',q,[[[n,12,1] for n in ('drums','bass','melody')],[['Calm',0,4,0,0],['Tense',4,4,1,1],['Battle',8,4,2,2]],[['Start',0],['Build',4],['Drop',8]],['Section','drums_Volume','bass_Volume','melody_Volume']]); fmod(a,'music-3','return E("Level")[0].groupTracks[0].modules[0]')
def engine(a):
    """Engine"""
    session(a,'engine-session',12); a.lua('place("Vehicles") box("Event","Engine") add("Parameter","RPM") add("Minimum","1000","Parameter")'); a.lua('add("Maximum","9000","Parameter")'); a.lua('add("Single Instrument","$region") add("Parameter Sheet","RPM","Single Instrument")'); a.lua('add("Position","$region","Single Instrument") add("Length","2000","Single Instrument")'); a.lua('settle()'); win(a,'engine-1',640); a.lua('add("Loop","on","Single Instrument") add("Autopitch",nil,"Single Instrument")'); a.lua('add("Root Pitch","$region","Autopitch")'); a.lua('settle()'); rows(a,'engine'); win(a,'engine-2',760); print(a.lua('return go()'))
    q=a.js('var e=E("Engine")[0],p=e.parameters[0].preset;return [p.minimum,p.maximum,p.initialValue,e.groupTracks.map(function(g){return g.modules.map(function(m){return [m.name,m.start,m.length,m.looping,m.parameter.preset.presetOwner.name,m.modulators.map(function(x){return [x.entity,x.nameOfPropertyBeingModulated,x.root]})]})})]'); print(q)
    check('four loops on the RPM sheet, each at its own root',q[3],[[[str(n),n,2000,True,'RPM',[['AutopitchModulator','pitch',n]]] for n in (1000,3000,5000,7000)]]); check('range',q[:3],[1000,9000,1000]); fmod(a,'engine-3','return E("Engine")[0].groupTracks[0].modules[1]')
def mixer(a):
    """Jump"""
    a.lua('place("Player") box("Event","$region") add("Audio Track") add("Position")'); a.lua('add("Group Bus","SFX") add("Output Bus","SFX")'); a.lua('add("New Bank","Player") add("Bank","Player")'); a.lua('add("Max Instances","3")'); a.lua('add("Reverb",nil,"Group Bus")'); a.lua('add("Multi Instrument","$track","Audio Track") add("Random","Pitch","Multi Instrument")'); a.lua('add("Amount","2","Random")'); a.lua('settle()'); rows(a,'mixer'); win(a,'mixer-1',760); print(a.lua('return {C.look.problems,go()}'))
    q=a.js('var e=E("jump")[0];return [e.mixerInput.output.name,e.banks.map(function(b){return b.name}),e.automatableProperties.maxVoices,e.mixerInput.output.effectChain.effects.map(function(x){return x.entity}),e.groupTracks.map(function(g){return g.modules[0].modulators.map(function(x){return [x.entity,x.nameOfPropertyBeingModulated,x.amount]})})]'); print(q); check('bus, bank and limit',q[:3],['SFX',['Player'],3]); check('reverb and random pitch',(['SFXReverbEffect' in q[3]],q[4]),([True],[[['RandomizerModulator','pitch',2]]]*3)); check('says what was made',a.lua('return C.status.text'),'1 new event, 1 new Group Bus, 1 new Bank. Save the project in FMOD to keep it.'); fmod(a,'mixer-2','return E("jump")[0].groupTracks[0].modules[0]')
for f in (variations,layers,surfaces,music,engine,mixer): tutorial(f)
done()
