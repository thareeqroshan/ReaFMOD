"""Makes the example sessions in examples/ that the tutorials use: every sound is generated here. No arguments."""
import sys, math, random, array, wave, subprocess, shutil, json, time; from reaperlab import *
OUT=LAB.parent/'examples'; SR=48000; TAU=2*math.pi; rnd=random.Random(7)
def save(folder,name,s,peak=.6):
    d=OUT/folder/'Media'; d.mkdir(parents=True,exist_ok=True); m=max(abs(x) for x in s) or 1; w=wave.open(str(d/'t.wav'),'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes(array.array('h',[int(x/m*peak*32767) for x in s]).tobytes()); w.close(); subprocess.run(['ffmpeg','-y','-loglevel','error','-i',str(d/'t.wav'),'-map_metadata','-1','-fflags','+bitexact','-flags:a','+bitexact',str(d/(name+'.flac'))],check=True); (d/'t.wav').unlink()
def noise(n,lo,hi): # noise between two frequencies
    a=b=0; out=[]; ka,kb=1-math.exp(-TAU*hi/SR),1-math.exp(-TAU*lo/SR)
    for _ in range(n): a+=ka*(rnd.uniform(-1,1)-a); b+=kb*(a-b); out.append(a-b)
    return out
def env(n,rise,fall): return [min(1,i/(rise*SR))*math.exp(-max(0,i/SR-rise)/fall) for i in range(n)]
def mul(a,b): return [x*y for x,y in zip(a,b)]
def mix(*p):
    out=[0]*max(at+len(s) for at,_,s in p)
    for at,g,s in p:
        for i,x in enumerate(s): out[at+i]+=g*x
    return out
def tone(n,f0,f1,drop=.05): # a sine that falls from f0 to f1
    ph=0; out=[]
    for i in range(n): ph+=TAU*(f1+(f0-f1)*math.exp(-i/SR/drop))/SR; out.append(math.sin(ph))
    return out
def sounds():
    for v in range(1,4):
        n=int(.5*SR); save('Jump','whoosh %d'%v,mul(noise(n,500+80*v,2600+500*v),env(n,.16+.02*v,.07))); n=int(.22*SR); save('Jump','cloth %d'%v,mul(noise(n,1500,6000+700*v),env(n,.02,.05)),.35)
        n=int(.4*SR); save('Jump','land %d'%v,mix((0,1,mul(tone(n,150+12*v,48),env(n,.001,.09))),(0,.7,mul(noise(n,200,1800),env(n,.001,.03)))))
    for v in range(1,5):
        n=int(.25*SR); save('Footsteps','grass %d'%v,mul(noise(n,900,5200+400*v),env(n,.02,.045)),.4); save('Footsteps','stone %d'%v,mix((0,1,mul(noise(n,1800+150*v,9000),env(n,.0005,.014))),(0,.35,mul(tone(n,900+40*v,520,.01),env(n,.0005,.02)))))
        save('Footsteps','wood %d'%v,mix((0,1,mul(tone(n,260+14*v,170,.02),env(n,.0005,.05))),(0,.5,mul(noise(n,500,3000),env(n,.0005,.012)))))
    beat=SR//2; bars=8*beat; kick=mul(tone(int(.3*SR),160,46),env(int(.3*SR),.001,.1)); hat=mul(noise(int(.06*SR),7000,14000),env(int(.06*SR),.0005,.015)); snare=mul(noise(int(.2*SR),700,7000),env(int(.2*SR),.0005,.06))
    def pluck(f,d,h): n=int(d*SR); return mul([sum(math.sin(TAU*f*k*i/SR)/k**h for k in range(1,6)) for i in range(n)],env(n,.004,d/3))
    A=55.0; st=lambda x:2**(x/12)
    for s,(ks,hs,bn,ml) in enumerate([([0,4],range(0,8,2),[0,0,5,3],[12,15,19,15]),([0,2.5,4,6.5],range(8),[0,0,5,5,3,3,7,7],[12,15,19,24,22,19,15,14]),([0,1,2,3,4,5,6,7],[x/2 for x in range(16)],[0,12]*8,[24,27,31,27,24,22,19,22,24,27,31,34,36,34,31,27])],1):
        cut=lambda x:(x+[0]*bars)[:bars]
        save('Music','drums %d'%s,cut(mix(*[(int(b*beat),1,kick) for b in ks],*[(int(b*beat),.35,hat) for b in hs],*([(int(b*beat),.6,snare) for b in (1,3,5,7)] if s>1 else []))))
        save('Music','bass %d'%s,cut(mix(*[(i*bars//len(bn),1,pluck(A*st(x),8/len(bn)*.5,1.2)) for i,x in enumerate(bn)])),.5); save('Music','melody %d'%s,cut(mix(*[(i*bars//len(ml),1,pluck(A*4*st(x-12),8/len(ml)*.5,1.6)) for i,x in enumerate(ml)])),.4)
    for rpm in (1000,3000,5000,7000): # whole periods, so the loops have no click
        f=rpm/60*2; n=round(round(2*f)/f*SR); g=[sum(math.sin(TAU*round(2*f)*k*i/n+k)/k**.8 for k in range(1,14)) for i in range(n)]; save('Engine','engine %d'%rpm,g,.45)
LUA=r'''
local OUT="%s/" local function S(k,x) reaper.GetSetProjectInfo_String(0,k,x,true) end local function N(k,x) reaper.GetSetProjectInfo(0,k,x,true) end
local function new() reaper.Main_OnCommand(40859,0) reaper.SetCurrentBPM(0,120,false) end
local function track(name,color) local n=reaper.CountTracks(0) reaper.InsertTrackAtIndex(n,true) local T=reaper.GetTrack(0,n) reaper.GetSetMediaTrackInfo_String(T,"P_NAME",name,true) reaper.SetMediaTrackInfo_Value(T,"I_CUSTOMCOLOR",color|0x1000000) return T end
local function item(T,file,at) local s=reaper.PCM_Source_CreateFromFile(OUT..file) local it=reaper.AddMediaItemToTrack(T) local tk=reaper.AddTakeToMediaItem(it) reaper.SetMediaItemTake_Source(tk,s) reaper.SetMediaItemInfo_Value(it,"D_POSITION",at) reaper.SetMediaItemInfo_Value(it,"D_LENGTH",(reaper.GetMediaSourceLength(s))) reaper.SetMediaItemInfo_Value(it,"B_LOOPSRC",0) reaper.GetSetMediaItemTakeInfo_String(tk,"P_NAME",file:match("([^/]*)%%.flac$"),true) end
local function region(n,a,b,name) reaper.AddProjectMarker2(0,true,a,b,name,n,0) end
local function done(folder,pattern,source,bounds) S("RENDER_PATTERN",pattern) S("RENDER_FILE","") S("RENDER_FORMAT","ZXZhdxgAAQ==") N("RENDER_SETTINGS",source) N("RENDER_BOUNDSFLAG",bounds) N("RENDER_SRATE",48000) N("RENDER_CHANNELS",1) N("PROJECT_SRATE",48000) N("PROJECT_SRATE_USE",1) N("RENDER_ADDTOPROJ",0)
 reaper.SetEditCurPos(0,true,false) reaper.UpdateTimeline() reaper.Main_SaveProjectEx(0,OUT..folder.."/"..folder..".RPP",0) end
local ok,err=xpcall(function()
 new() local w,c,l=track("whoosh",0xD98E4A),track("cloth",0x6FBF73),track("land",0x4A7BD9)
 for i=1,3 do local t=(i-1)*2 item(w,"Jump/Media/whoosh "..i..".flac",t) item(c,"Jump/Media/cloth "..i..".flac",t+({.05,.062,.071})[i]) item(l,"Jump/Media/land "..i..".flac",t+({.52,.535,.549})[i]) region(i,t,t+1.2,"jump") for _,T in ipairs{w,c,l} do reaper.SetRegionRenderMatrix(0,i,T,1) end end
 done("Jump","$track_$region_$regionnumber",8,3)
 new() local T=track("footsteps",0x8A6D3B) local n=0 for _,s in ipairs{"grass","stone","wood"} do for v=1,4 do n=n+1 local t=(n-1)*.5 item(T,"Footsteps/Media/"..s.." "..v..".flac",t) region(n,t,t+.3,s) reaper.SetRegionRenderMatrix(0,n,reaper.GetMasterTrack(0),1) end end
 done("Footsteps","footstep_$region_$regionnumber",8,3)
 new() for k,x in ipairs{{"drums",0xD95F4A},{"bass",0x4A7BD9},{"melody",0xA66FD9}} do local T=track(x[1],x[2]) for s=1,3 do item(T,"Music/Media/"..x[1].." "..s..".flac",(s-1)*4) end end
 for s,name in ipairs{"Calm","Tense","Battle"} do region(s,(s-1)*4,s*4,name) reaper.AddProjectMarker2(0,false,(s-1)*4,0,({"Start","Build","Drop"})[s],s,0) end for i=0,2 do reaper.SetTrackSelected(reaper.GetTrack(0,i),true) end
 done("Music","music_$track",128,1)
 new() local E=track("engine",0x5F9EA0) for i,rpm in ipairs{1000,3000,5000,7000} do local t=(i-1)*3 item(E,"Engine/Media/engine "..rpm..".flac",t) region(i,t,t+reaper.GetMediaItemInfo_Value(reaper.GetTrackMediaItem(E,i-1),"D_LENGTH"),tostring(rpm)) reaper.SetRegionRenderMatrix(0,i,reaper.GetMasterTrack(0),1) end
 done("Engine","engine_$region",8,3)
end,debug.traceback)
local f=io.open(OUT.."../tests/reaper/staging/examples.txt","w") f:write(ok and "ok" or err) f:close()
'''
shutil.rmtree(OUT,ignore_errors=True); sounds(); (LAB/'reaper/staging').mkdir(parents=True,exist_ok=True); done=LAB/'reaper/staging/examples.txt'; done.unlink(missing_ok=True); f=LAB/'reaper/staging/examples.lua'; f.write_text(LUA%str(OUT).replace('\\','/'),encoding='utf-8')
R=Reaper(str(f))
try: print(R.wait_file(done,40))
finally: R.kill()
for p in OUT.rglob('peaks'): shutil.rmtree(p)
for p in OUT.rglob('*.RPP'): p.write_bytes(p.read_bytes().replace(('%s/%s/'%(str(OUT).replace('\\','/'),p.stem)).encode(),b'')) # paths that work on any PC
for p in OUT.rglob('*.RPP'): t=p.read_text(encoding='utf-8',errors='replace'); print(p.name,len(t),'media outside the folder:',[l for l in t.splitlines() if 'FILE "' in l and (':' in l or '..' in l)][:3],'regions',t.count('MARKER '))
print('total KB',sum(p.stat().st_size for p in OUT.rglob('*') if p.is_file())//1024)
