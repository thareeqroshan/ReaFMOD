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
local function row(n,nth) local r,i=nil,0 walk(C.rows,function(x) if W.rows[x.t].n==n then i=i+1 if i==(nth or 1) then r=x end end end) return r or error("no row "..n) end
local function name(x) return select(2,W.split(x)) end
function add(n,v,to,nth) -- + Add, or the + of a row; then search, choose, type
 local had={} walk(C.rows,function(x) had[x.id]=true end)
 if to then local r,k=row(to,nth),0 local at walk(C.rows,function(x) if W.rows[x.t].add then k=k+1 if x==r then at=k end end end) press("+",at) else press("+ Add") end
 PAUSE(.3) fill("search",n) PAUSE(.2) press(n) PAUSE(.3)
 U.close() local new walk(C.rows,function(x) if not had[x.id] then new=new or x end end) if v and new.v~=v then box(new,v) end end
function box(x,v) if type(x)=="string" then x=row(x) end local k,at=0,nil walk(C.rows,function(y) if name(y)==name(x) and not W.rows[y.t].plain then k=k+1 if y==x then at=k end end end) fill(name(x),v,at) PAUSE(.3) end
function list(n,typed) U.show(row(n),typed) PAUSE(1.5) end -- the list under a box, as if somebody typed there
function unlist() U.close() PAUSE(.2) end
function dump() local o={} walk(C.rows,function(x,l) o[#o+1]=("%s%s%s"):format(("  "):rep(l),W.rows[x.t].n..(" "):rep(28-2*l-#W.rows[x.t].n),x.v):gsub("%s+$","") end) return table.concat(o,"\n") end
function go() settle() press("Render to FMOD") wait(function() return C.status and not C.busy end,90) PAUSE(1.5) return C.status.text end
'''
HELP2=r'''
local function leave(x) local names=W.rows[x.t].names if W.paths[names] then local all repeat all=C.choices(names) coroutine.yield() until all x.v=require("list").done(x,{home=C.home(x),names=all,files=C.session.files}) end C.changed() end -- as when somebody leaves the box
function add(n,v,to,nth) local target if to then local i=0 plan.each(C.rows,function(x) if W.rows[x.t].n==to then i=i+1 if i==(nth or 1) then target=x end end end) else for _,x in ipairs(C.rows) do target=x end end
 for _,m in ipairs(W.menu(target)) do if m.n==n then local x=C.row(m.t,v or m.v) target.rows[#target.rows+1]=x leave(x) return end end error("+ Add has no "..n.." in "..W.rows[target.t].n) end
function box(x,v) if type(x)=="string" then x=find(x) end x.v=v leave(x) end
function list() end function unlist() end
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
    a.lua('box("Event","Footsteps/$region")'); a.lua('settle()'); rows(a,'variations'); win(a,'variations-2',580); print(a.lua('return go()'))
    check('three events with four sounds each',[(x[0],[(m[0],len(m[3])) for m in x[1][0][1]]) for x in a.tree()],[('Footsteps/'+s,[('MultiSound',4)]) for s in ('grass','stone','wood')]); fmod(a,'variations-3','return E("grass")[0].groupTracks[0].modules[0]')
def layers(a):
    """Jump"""
    session(a,'jump-session',5.6); a.lua('box("Event","Player/$region")'); a.lua('settle()'); win(a,'layers-1',490); HIDDEN or a.lua('press("+ Add")'); win(a,'layers-add',580); a.lua('add("Timeline")' if HIDDEN else 'press("Timeline") PAUSE(.3)'); a.lua('add("Audio Track",nil,"Timeline") settle()'); rows(a,'layers'); win(a,'layers-2',650); print(a.lua('return go()'))
    t=a.tree(); check('one event, three tracks at their own times',[(x[0],[(g[0],g[1][0][0],round(g[1][0][1],2),len(g[1][0][3])) for g in x[1]]) for x in t],[('Player/jump',[('whoosh','MultiSound',0,3),('cloth','MultiSound',.05,3),('land','MultiSound',.52,3)])]); print(t); fmod(a,'layers-4','return E("jump")[0]')
    print('-- rendering again'); a.js('var e=E("jump")[0];e.name="hero_jump";e.groupTracks[0].mixerGroup.volume=-6;e.groupTracks[2].modules[0].start=.6;return 1'); a.lua('local it=reaper.GetTrackMediaItem(reaper.GetTrack(0,1),0) reaper.SetMediaItemInfo_Value(it,"D_VOL",.5) reaper.SetMediaItemInfo_Value(it,"D_POSITION",.08) reaper.UpdateArrange()'); print(a.lua('return go()')); win(a,'again-1',650)
    q=a.js('var e=E("hero_jump")[0];return [e.groupTracks[0].mixerGroup.volume,+e.groupTracks[2].modules[0].start.toFixed(3),E("jump").length,+e.groupTracks[1].modules[0].start.toFixed(3)]'); check('name, volume and moved instrument are kept, the cloth followed REAPER',q,[-6,.6,0,.062]); check('says so',a.lua('return C.status.text'),'1 event updated, 3 files updated. Kept 1 change you made in FMOD. Save the project in FMOD to keep it.')
def surfaces(a):
    """Footsteps"""
    a.lua('box("Event","Player/Footsteps") add("Timeline") add("Audio Track","$region","Timeline")'); a.lua('settle()'); win(a,'surfaces-1',640); a.lua('add("Multi Instrument",nil,"Audio Track") add("Parameter Condition","Surface = ","Multi Instrument")'); a.lua('settle() list("Parameter Condition","Surface = ")'); win(a,'surfaces-list',870); a.lua('unlist() box("Parameter Condition","Surface = $region") settle()'); rows(a,'surfaces'); win(a,'surfaces-2',750); print(a.lua('return go()'))
    q=a.js('var e=E("Footsteps")[0],p=e.parameters[0].preset;return [p.presetOwner.name,p.enumerationLabels,e.groupTracks.map(function(g){var m=g.modules[0],c=m.triggerConditions[0];return [g.mixerGroup.name,m.sounds.length,c.minimum,c.maximum]})]'); print(q); check('one track per surface, each with its condition',q,['Surface',['grass','stone','wood'],[['grass',4,0,0],['stone',4,1,1],['wood',4,2,2]]]); fmod(a,'surfaces-3','return E("Footsteps")[0].groupTracks[1].modules[0]')
def music(a):
    """Music"""
    session(a,'music-session',12.4); a.lua('box("Event","Music/Level") add("Timeline") add("Audio Track",nil,"Timeline")'); a.lua('add("Loop Region",nil,"Timeline")'); a.lua('settle()'); win(a,'music-1',700); a.lua('add("Parameter Condition","Section = $region","Loop Region")'); a.lua('add("Destination Marker",nil,"Timeline")'); a.lua('add("Volume Automation","$track_Volume","Audio Track")'); a.lua('settle()'); rows(a,'music'); win(a,'music-2',850); print(a.lua('return go()'))
    q=a.js('var e=E("Level")[0],m=e.timeline.markers;return [e.groupTracks.map(function(g){return [g.mixerGroup.name,g.modules[0].length,g.mixerGroup.automators.length]}),m.filter(function(x){return x.entity=="LoopRegion"}).map(function(x){var c=x.triggerConditions[0];return [x.name,x.position,x.length,c.minimum,c.maximum]}).sort(function(a,b){return a[1]-b[1]}),m.filter(function(x){return x.entity=="NamedMarker"}).map(function(x){return [x.name,x.position]}).sort(function(a,b){return a[1]-b[1]}),e.parameters.map(function(p){return p.preset.presetOwner.name})]'); print(q); check('markers do not cover the loop regions',a.js('return E("Level")[0].markerTracks.map(function(t){return t.markers.map(function(m){return m.name}).sort()})'),[['Battle','Calm','Tense'],['Build','Drop','Start']])
    check('tracks, loops, markers and parameters',q,[[[n,12,1] for n in ('drums','bass','melody')],[['Calm',0,4,0,0],['Tense',4,4,1,1],['Battle',8,4,2,2]],[['Start',0],['Build',4],['Drop',8]],['Section','drums_Volume','bass_Volume','melody_Volume']]); fmod(a,'music-3','return E("Level")[0].groupTracks[0].modules[0]')
def engine(a):
    """Engine"""
    session(a,'engine-session',12); a.lua('box("Event","Vehicles/Engine")'); a.lua('add("Parameter Sheet","RPM") add("Audio Track","Loops","Parameter Sheet") add("Single Instrument",nil,"Audio Track")'); a.lua('add("Position",nil,"Single Instrument")' if HIDDEN else 'settle()'); a.lua('box("Position","$region")'); a.lua('add("Crossfade","500","Parameter Sheet")'); a.lua('settle()'); win(a,'engine-1',700); a.lua('add("Loop",nil,"Single Instrument")'); a.lua('settle()'); rows(a,'engine'); win(a,'engine-2',740); print(a.lua('return go()'))
    q=a.js('var e=E("Engine")[0],p=e.parameters[0].preset;return [p.minimum,p.maximum,p.initialValue,e.groupTracks.map(function(g){return g.modules.map(function(m){return [m.audioFile.assetPath,m.start,m.length,m.looping,m.parameter.preset.presetOwner.name]})})]'); print(q)
    check('four loops on the RPM sheet',q[3],[[["Vehicles/engine_%d.wav"%n,n,2500 if n<7000 else 2000,True,'RPM'] for n in (1000,3000,5000,7000)]]); check('range',q[:3],[1000,9000,1000]); fmod(a,'engine-3','return E("Engine")[0].groupTracks[0].modules[1]')
def mixer(a):
    """Jump"""
    a.lua('box("Event","Player/$region") add("Timeline") add("Audio Track",nil,"Timeline")'); a.lua('add("Output Bus","SFX/Player") add("Bank","Player")'); a.lua('settle()'); rows(a,'mixer'); win(a,'mixer-1',750); print(a.lua('return {C.look.problems,go()}'))
    q=a.js('var e=E("jump")[0];return [e.mixerInput.output.getPath(),e.banks.map(function(b){return b.name})]'); print(q); check('bus and bank',q,['bus:/SFX/Player',['Player']]); check('says what was made',a.lua('return C.status.text'),'1 new event, 1 new Bank, 1 new Output Bus, 9 new files. Save the project in FMOD to keep it.'); fmod(a,'mixer-2','return E("jump")[0].groupTracks[0].modules[0]')
def presets(a):
    """Footsteps"""
    FILE=LAB/'reaper/cfg/ReaFMOD presets.json'; FILE.unlink(missing_ok=True); now=lambda: a.lua('settle() return {C.preset or "-",C.rows[1].v,C.differs()}')
    def save(n): a.lua('C.keep("%s")'%n if HIDDEN else 'press("Preset") PAUSE(.4) press("Save as new preset…") PAUSE(.4) fill("name","%s") PAUSE(.4) press("Save") PAUSE(.4)'%n)
    def choose(n): a.lua('C.choose("%s")'%n if HIDDEN else 'press("Preset") PAUSE(.4) press("%s") PAUSE(.4)'%n)
    try:
        a.lua('box("Event","Player/Footsteps") add("Timeline") add("Audio Track","$region","Timeline") add("Multi Instrument",nil,"Audio Track") add("Parameter Condition","Surface = $region","Multi Instrument") settle()'); rows(a,'surfaces'); save('Footsteps'); check('saved the footsteps',now(),['Footsteps','Player/Footsteps',False])
        shutil.copytree(REPO/'examples/Music',WORK/'Music'); a.lua('reaper.Main_OnCommand(40859,0) reaper.Main_openProject("noprompt:%s") PAUSE(1.5) ready() settle()'%str(WORK/'Music/Music.RPP').replace('\\','/')); a.lua('box("Event","Music/Level") add("Timeline") add("Audio Track",nil,"Timeline") add("Loop Region",nil,"Timeline") add("Parameter Condition","Section = $region","Loop Region") add("Destination Marker",nil,"Timeline") add("Volume Automation","$track_Volume","Audio Track") settle()'); rows(a,'music'); save('Music'); check('saved the music',now(),['Music','Music/Level',False])
        a.lua('reaper.Main_OnCommand(40859,0) track("steps",{1,2,3,4}) for i,n in ipairs{"grass","grass","stone","stone"} do region(n,i,i+.5,i) end settle()'); choose('Footsteps'); check('a new project has the preset',now(),['Footsteps','Player/Footsteps',False]); rows(a,'surfaces'); check('but no files yet',a.lua('return #C.session.files'),0); a.lua('matrix() settle()'); check('the regions give files',a.lua('return #C.session.files'),4); print(a.lua('return go()')); check('in FMOD',events(a),['Player/Footsteps'])
        a.lua('box("Event","%sEnemy/Footsteps")'%('' if HIDDEN else '/')); check('changed in this project',now(),['Footsteps','Enemy/Footsteps',True]); HIDDEN or a.lua('press("Preset")'); win(a,'presets-1',760); HIDDEN or a.lua('press("No preset") PAUSE(.4)'); choose('Music'); check('the music',now(),['Music','Music/Level',False]); choose('Footsteps'); check('the change is still there',now(),['Footsteps','Enemy/Footsteps',True])
        a.lua('C.choose("Footsteps",true)' if HIDDEN else 'press("Preset") PAUSE(.4) press("Go back to the saved preset") PAUSE(.4)'); check('back to the saved preset',now(),['Footsteps','Player/Footsteps',False])
    finally: FILE.unlink(missing_ok=True)
for f in (variations,layers,surfaces,music,engine,mixer,presets): tutorial(f)
done()
