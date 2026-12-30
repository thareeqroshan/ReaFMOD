"""Drives the real ReaFMOD code in a hidden REAPER, connected to a headless FMOD Studio."""
import json, os, shutil, time; from fmodlab import *; from reaperlab import Reaper
WORK=LAB/'reaper/staging'
SETUP=r'''
local S=function(k,x) return select(2,reaper.GetSetProjectInfo_String(0,k,x or "",x~=nil)) end local N=function(k,x) reaper.GetSetProjectInfo(0,k,x,true) end
function track(name,items,wavfile) reaper.InsertTrackAtIndex(reaper.CountTracks(0),false) local T=reaper.GetTrack(0,reaper.CountTracks(0)-1) reaper.GetSetMediaTrackInfo_String(T,"P_NAME",name,true)
 for _,p in ipairs(items) do local it=reaper.AddMediaItemToTrack(T) reaper.SetMediaItemTake_Source(reaper.AddTakeToMediaItem(it),reaper.PCM_Source_CreateFromFile(WAV..(wavfile or "s.wav"))) reaper.SetMediaItemInfo_Value(it,"D_POSITION",p) reaper.SetMediaItemInfo_Value(it,"D_LENGTH",.25) reaper.SetMediaItemInfo_Value(it,"D_FADEINLEN",0) reaper.SetMediaItemInfo_Value(it,"D_FADEINLEN_AUTO",0) end return T end
function region(name,a,b,n) return reaper.AddProjectMarker2(0,true,a,b,name,n or -1,0) end
function matrix() local i=0 while true do local ok,isr,_,_,_,num=reaper.EnumProjectMarkers(i) if ok==0 then break end if isr then for t=0,reaper.CountTracks(0)-1 do reaper.SetRegionRenderMatrix(0,num,reaper.GetTrack(0,t),1) end end i=i+1 end end
function settings(pattern,src,bounds,rate) S("RENDER_PATTERN",pattern) S("RENDER_FILE",WAV.."keep") S("RENDER_FORMAT","ZXZhdxgAAQ==") N("PROJECT_SRATE",rate or 48000) N("PROJECT_SRATE_USE",1) N("RENDER_SETTINGS",src) N("RENDER_BOUNDSFLAG",bounds) N("RENDER_SRATE",48000) N("RENDER_CHANNELS",1) N("RENDER_ADDTOPROJ",0) end
for name,t in pairs{Event="Event",Sheet="sheet",Actions="ActionSheet",Track="GroupTrack",Multi="MultiSound"} do _G[name]=function(v,...) return C.row(t,v,{...}) end end
function Timeline(...) return C.row("timeline","",{...}) end function Single(...) return C.row("SingleSound","",{...}) end
function find(n,rows) for _,x in ipairs(rows or C.rows) do if W.rows[x.t].n==n then return x end local y=find(n,x.rows) if y then return y end end end
function names(nodes) local o={} for i,n in ipairs(nodes) do local s=n.t..":"..tostring(n.n or "-") if n.files then s=s.."x"..#n.files end o[i]=#n["in"]>0 and {s,names(n["in"])} or s end return o end
'''
class App:
    def __init__(s,version,name,window=False,studio=False):
        shutil.rmtree(WORK,ignore_errors=True); WORK.mkdir(parents=True); s.n=0; s.proj=fresh(version,name); s.assets=s.proj.parent/'Assets'; s.version=version
        import math,array,wave
        for fn,f in (('s.wav',400),('t.wav',700)):
            w=wave.open(str(WORK/fn),'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(48000); w.writeframes(array.array('h',[int(12000*math.cos(2*math.pi*f*i/48000)) for i in range(12000)]).tobytes()); w.close()
        (LAB/'reaper/drive.cfg').write_text('%s\n%s\n%s\n'%(str(WORK).replace('\\','/'),str(os.environ.get('LIB') or LAB.parent/'ReaFMOD/lib').replace('\\','/'),'window' if window else ''))
        if studio: from reaperlab import StudioWindow; s.fmod=StudioWindow(version,s.proj,*studio)
        else: s.fmod,_=launch(version,s.proj,60)
        s.c=Client(timeout=30); s.c.until(b'\0')
        s.reaper=Reaper(str(LAB/'reaper/drive.lua'),visible=window)
        try: s.lua('WAV="%s/" %s'%(str(WORK).replace('\\','/'),SETUP),60)
        except BaseException: s.close(); raise
    def lua(s,code,timeout=60):
        s.n+=1; t=WORK/'tmpc'; t.write_text(code,encoding='utf-8'); os.replace(t,WORK/('cmd%d.lua'%s.n)); r=s.reaper.wait_file(WORK/('out%d.json'%s.n),timeout)
        try: j=json.loads(r)
        except ValueError: raise RuntimeError(r[:1500])
        if 'error' in j: raise RuntimeError(j['error'][:1800])
        return j.get('v')
    def shot(s,name,popup=False):
        from reaperlab import capture
        (LAB/'out').mkdir(exist_ok=True); return capture(s.reaper.pid,'' if popup else 'ReaFMOD',str(LAB/'out'/(name+'.png')))
    def keys(s,*what):
        from reaperlab import press_keys, W, C, u
        s.lua('KEYS=true reaper.JS_Window_SetFocus(reaper.JS_Window_Find("ReaFMOD",true))'); out=[]; T=C.WINFUNCTYPE(W.BOOL,W.HWND,W.LPARAM)
        def cb(h,_):
            p=W.DWORD(); u.GetWindowThreadProcessId(h,C.byref(p)); b=C.create_unicode_buffer(99); u.GetWindowTextW(h,b,99)
            if p.value==s.reaper.pid and u.IsWindowVisible(h) and b.value=='ReaFMOD': out.append(h)
            return True
        u.EnumWindows(T(cb),0); press_keys(out[0],what)
    def js(s,body): return s.c.call('var P=studio.project,M=P.model,E=function(n){return M.Event.findInstances().filter(function(e){return e.isValid&&e.name===n})};'+body)
    def tree(s): return s.js('return M.Event.findInstances().filter(function(e){return e.isValid}).map(function(e){return [e.getPath().slice(7),e.groupTracks.map(function(g){return [g.mixerGroup.name,g.modules.map(function(m){return [m.entity,+m.start.toFixed(4),+m.length.toFixed(4),(m.sounds||[m]).map(function(x){return x.audioFile?x.audioFile.assetPath:"-"})]})]})]}).sort(function(a,b){return a[0]<b[0]?-1:1})')
    def close(s):
        try: s.reaper.kill()
        finally: s.fmod.kill(); s.fmod.wait() if hasattr(s.fmod,'wait') else None
    def build(s):
        s.js('return P.save()'); R=subprocess.run([ROOT+s.version+'\\fmodstudiocl.exe','-build','-platforms','Desktop',str(s.proj)],capture_output=True,text=True,timeout=90); return R.returncode
ok=bad=0
def connected(): # did ReaFMOD put its part into the FMOD project that is open?
    c=Client(timeout=10); c.until(b'\0')
    try: return c.call('return Object.keys(globalThis).some(function(k){return k.indexOf("__reafmod")===0})')
    finally: c.close()
def check(name,got,want=True):
    global ok,bad; good=got==want
    if good: ok+=1; print('  ok   '+name)
    else: bad+=1; print('  FAIL '+name+'\n       got  %s\n       want %s'%(str(got)[:700],str(want)[:700]))
def done(): print('%d ok, %d failed'%(ok,bad))
