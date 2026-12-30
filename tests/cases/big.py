"""How long everything takes in a big project: 2,000 events in FMOD, 500 files in REAPER. Real times, no checks. Making the FMOD project takes some minutes, once for each version. argv: version, --window for the window too. LIB=folder: with another version of lib"""
import sys, applab; from applab import *; V=sys.argv[1]; WINDOW='--window' in sys.argv; BASE=LAB/'fmod'/V/'BigBase'
if WINDOW:
    from reaperlab import idle
    if idle()<300 and '--now' not in sys.argv: sys.exit('Someone is using this PC. Try later, or add --now.')
def make():
    p=fresh(V,'BigBase'); assets=p.parent/'Assets'
    for i in range(4000): wav(assets/('Audio/f%04d.wav'%i),.1,8000)
    f,_=launch(V,p,60); c=Client(timeout=300); c.until(b'\0'); call=lambda s: c.call('var P=studio.project,M=P.model,w=P.workspace;'+s,300)
    try:
        call('var G=globalThis.__big={f:[],b:[],p:[],k:[]};for(var i=0;i<40;i++){var x=P.create("EventFolder");x.name="Folder "+(100+i);x.folder=i<10?w.masterEventFolder:G.f[i%10];G.f.push(x)}for(i=0;i<300;i++){x=P.create("MixerGroup");x.name="Bus "+(100+i);x.output=i<30?w.mixer.masterBus:G.b[i%30];G.b.push(x)}for(i=0;i<200;i++)G.p.push(w.addGameParameter({name:"Param "+(100+i),type:P.parameterType.User,min:0,max:10}));for(i=0;i<30;i++){x=P.create("Bank");x.name="Bank "+(100+i);x.folder=w.masterBankFolder;G.k.push(x)}return 1')
        for i in range(0,2000,20):
            call('''var G=globalThis.__big,root=P.filePath.replace(/[^\\/\\\\]*$/,"")+"Assets/Audio/f";for(var i=%d;i<%d;i++){var e=P.create("Event");e.name="Event "+(1000+i);e.folder=G.f[i%%40];e.mixerInput.output=G.b[i%%300];e.relationships.banks.add(G.k[i%%30]);var y=e.addGameParameter(G.p[i%%200]);
              for(var t=0;t<2;t++){var g=e.addGroupTrack("Track "+(t+1)),m=g.addSound(e.timeline,"MultiSound",0,1);for(var s=0;s<2;s++){var a=("000"+((i*4+t*2+s)%%4000)).slice(-4),q=P.create("SingleSound");q.audioFile=w.masterAssetFolder.getAsset("Audio/f"+a+".wav")||P.importAudioFile(root+a+".wav");q.owner=m}}}return 1'''%(i,i+20))
            if i%200==0: print(i,flush=True)
        call('return P.save()')
    finally: f.kill(); f.wait()
    (BASE/'done').write_text('1')
if not (BASE/'done').exists(): t=time.time(); make(); print('made in %d s'%(time.time()-t))
for d in [BASE/'.unsaved',*(x for x in (BASE/'Assets').iterdir() if x.name!='Audio')]: shutil.rmtree(d,ignore_errors=True) # of the last run. FMOD would ask to restore it
for x in (BASE/'Metadata').rglob('*.xml'): # FMOD writes one as soon as it reads a file
    if x.stat().st_mtime>(BASE/'done').stat().st_mtime+1: x.unlink()
applab.fresh=lambda v,n: BASE/'Lab.fspro'
a=App(V,'Big',window=WINDOW); t=time.time(); a.lua('ready()',90); print('===== %s, the first look at FMOD: %.1f s more'%(V,time.time()-t))
# P: what each part took: calls, all together, the longest. Parts can be in each other. "standstill" is one round of ReaFMOD in REAPER
T=r"""
local J,now=require"json",reaper.time_precise
local function part(t,k,name) local f=t[k] t[k]=function(...) local a=now() local out=table.pack(f(...)) local d=now()-a local n=type(name)=="function" and name(...) or name local p=PARTS[n] or {0,0,0} PARTS[n]={p[1]+1,p[2]+d,math.max(p[3],d)} return table.unpack(out,1,out.n) end end
PARTS={} part(require"session","read","read REAPER") part(plan,"build","plan") part(plan,"pack","pack") part(J,"decode","read answer") part(require"bridge","call",function(n) return "FMOD: "..n end) part(C,"update","standstill")
if U then part(U,"frame","window") end
function T(n,f) PARTS={} local t=now() f() local o={} for k,v in pairs(PARTS) do o[#o+1]={k,v[1],v[2]*1000,v[3]*1000} end table.sort(o,function(a,b) return a[3]>b[3] end) OUT[#OUT+1]={n,(now()-t)*1000,o,C.status and C.status.text or ""} end
function look() local had=C.look C.changed() wait(function() return C.look and C.look~=had and not C.busy end,250) end
function go() local x C.render(function(y) x=y end) wait(function() return x or C.status and C.status.bad and not C.busy end,900) end
function still(s) local t=now() wait(function() return now()-t>s end,s+9) end
"""
INSIDE='var R=globalThis[Object.keys(globalThis).filter(function(k){return k.indexOf("__reafmod")===0})[0]];'
def inside(): # what FMOD itself needed since the last time
    return a.js(INSIDE+'if(!R.real){R.real=R.call;R.log={};R.call=function(n,k){var t=Date.now(),r=R.real(n,k),l=R.log[n]=R.log[n]||[0,0,0,0];t=Date.now()-t;l[0]++;l[1]+=t;l[2]=Math.max(l[2],t);l[3]+=r.length;return r}}var o=R.log;R.log={};return o')
def show(title,code,timeout=900):
    inside()
    for n,t,parts,said in a.lua('OUT={} '+code+' return OUT',timeout):
        print('%-46s %8.0f ms   %s'%(title+': '+n,t,said))
        for k,c,s,m in parts: print('      %-24s %5d x %8.0f ms   longest %6.0f ms'%(k,c,s,m))
    for k,(c,t,m,size) in inside().items(): print('      inside FMOD: %-11s %5d x %8.0f ms   longest %6.0f ms   answers %d kB'%(k,c,t,m,size/1000))
ROWS={'50 events':'Event("New/$region",Timeline(Track("$track")),C.row("output","Bus 101"))','500 events':'Event("Other/$region $track",Timeline(Track("Audio 1")),C.row("output","Bus 101"))','50 with a parameter':'Event("New/$region",Sheet("Param 105",Track("$track",Single(C.row("position","$regionnumber")))))','500 sounds in one':'Event("One/All",Timeline(Track("Audio 1",Multi())))'}
try:
    a.lua('for t=1,10 do track(("track%02d"):format(t),{}) end for i=1,50 do region(("Sound %02d"):format(i),i*2,i*2+.5,i) end for t=0,9 do for i=1,50 do local it=reaper.AddMediaItemToTrack(reaper.GetTrack(0,t)) reaper.SetMediaItemTake_Source(reaper.AddTakeToMediaItem(it),reaper.PCM_Source_CreateFromFile(WAV.."s.wav")) reaper.SetMediaItemInfo_Value(it,"D_POSITION",i*2) reaper.SetMediaItemInfo_Value(it,"D_LENGTH",.25) end end matrix() settings("$track_$region",8,3) C.load() ready() '+T,240)
    show('REAPER','T("its own render of 500 files",function() reaper.Main_OnCommand(42230,0) end)')
    show('names','local B=require("bridge") for _,k in ipairs{"Event","parameter","bus","bank"} do T(k,function() local x wait(function() return C.run(function() x=B.call("choices",{type=k}) end,true) end) wait(function() return x end,60) end) end')
    for name,row in ROWS.items():
        show(name,'C.rows={%s} T("edited",look)'%row)
        show(name,'T("3 s of nothing",function() still(3) end)')
        show(name,'T("3 s with a fader that moves",function() for i=1,6 do reaper.SetMediaTrackInfo_Value(reaper.GetTrack(0,0),"D_VOL",1-i/100) reaper.Undo_OnStateChange("vol") still(.5) end end)')
    if WINDOW: # 2 seconds of each picture. "window" is the time for one, 30 times a second
        a.lua('C.rows={%s} C.save() look()'%ROWS['500 events']); show('window, 500 events','T("nothing open",function() still(2) end)')
        for what,find_it in (('list of events','C.rows[1]'),('list of buses','find("Output Bus")')):
            show('window',"local x=%s U.show(x) still(.5) T(%s,function() still(2) end) U.close()"%(find_it,json.dumps(what)))
            show('window',"local x=%s U.show(x,\"e\") still(.5) T(%s,function() still(2) end) U.close()"%(find_it,json.dumps(what+', something typed')))
            show('window',"local x=%s U.folder(x) still(.5) T(%s,function() still(2) end) U.close()"%(find_it,json.dumps(what+', the folders')))
        show('window','press("+ Add") still(.3) fill("search","e") still(1) T("+ Add with a search",function() still(2) end)')
        a.lua('C.rows={%s} C.save() look()'%ROWS['50 with a parameter'])
        show('window, 50 events with 500 places','T("nothing open",function() still(2) end) local x=find("Position") U.show(x) still(.5) T("list of a Position",function() still(2) end) U.close()')
        a.lua('C.keep("Big")'); show('window','T("with a preset",function() still(2) end)'); a.lua('C.forget("Big")')
        if '--only' in sys.argv: raise SystemExit
    for name in [x for x in sys.argv[2:] if x in ROWS] or ROWS:
        show(name,'C.rows={%s} look() T("render",go)'%ROWS[name]); show(name,'look() T("render again",go)')
finally: a.close()
