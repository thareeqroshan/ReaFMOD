"""Installs ReaFMOD with ReaPack into a brand-new REAPER, from a local copy of the index, and starts it like a user. argv: version, index.xml whose addresses start with http://127.0.0.1:8123/ (or an address on the internet)"""
import sys, threading, http.server, functools, shutil, re; from fmodlab import *; from reaperlab import *; from applab import check, done, connected
v,index=sys.argv[1],sys.argv[2]; web=index.startswith('https://'); CFG=LAB/'reaper/staging/fresh'; RS=pathlib.Path(os.environ['APPDATA'])/'REAPER'; REPO=LAB.parent
shutil.rmtree(CFG,ignore_errors=True); (CFG/'UserPlugins').mkdir(parents=True); shutil.copy2(RS/'UserPlugins/reaper_reapack-x64.dll',CFG/'UserPlugins'); shutil.copy2(LAB/'reaper/cfg/reaper.ini',CFG)
for n in ('reaper-vstplugins64.ini','reaper-clap-win64.ini'): shutil.copy2(LAB/'reaper/cfg'/n,CFG) # the finished plug-in scan
class H(http.server.SimpleHTTPRequestHandler):
    def translate_path(s,p): p=p.split('?')[0]; return index if p=='/index.xml' else str(REPO/p.lstrip('/'))
    def log_message(s,*a): pass
if not web: threading.Thread(target=http.server.ThreadingHTTPServer(('127.0.0.1',8123),H).serve_forever,daemon=True).start()
def script(name,body): f=CFG/(name+'.lua'); f.write_text('local OUT=[[%s]]\nlocal function say(s) local f=io.open(OUT.."/%s.txt","w") f:write(s) f:close() end\n'%(CFG,name)+body,encoding='utf-8'); return str(f)
def run(name,body,look=0,visible=False,wait=60):
    R=Reaper(script(name,body),cfg=CFG/'reaper.ini',visible=visible); r=R.wait_file(CFG/(name+'.txt'),wait); time.sleep(look); return R,r
R,r=run('install','''local ok,e=reaper.ReaPack_AddSetRepository("ReaFMOD","%s",true,1) reaper.ReaPack_ProcessQueue(true) reaper.Main_OnCommand(reaper.NamedCommandLookup("_REAPACK_SYNC"),0)
local t=reaper.time_precise() local function w() if reaper.file_exists(reaper.GetResourcePath().."/Scripts/ReaFMOD/ReaFMOD/lib/fmod.js") or reaper.time_precise()-t>50 then say(tostring(ok).." "..tostring(e)) else reaper.defer(w) end end w()'''%('http://127.0.0.1:8123/index.xml' if not web else index),4)
print('repository added:',r); print([w[1:] for w in R.windows()][:6]); R.kill()
got=sorted(str(p.relative_to(CFG/'Scripts/ReaFMOD')).replace('\\','/') for p in (CFG/'Scripts/ReaFMOD').rglob('*') if p.is_file()); print(got)
check('all files are installed',got,sorted('ReaFMOD/'+str(p.relative_to(REPO/'ReaFMOD')).replace('\\','/') for p in (REPO/'ReaFMOD').rglob('*') if p.is_file()))
check('and are the same',len(got)>0 and all((CFG/'Scripts/ReaFMOD'/g).read_bytes()==(REPO/g).read_bytes() for g in got))
kb=(CFG/'reaper-kb.ini').read_text(encoding='utf-8',errors='replace'); print(kb.strip()); check('one action in the action list',len(re.findall(r'^SCR.*ReaFMOD',kb,re.M)),1); cmd='_'+re.search(r'(RS[0-9a-f]+).*ReaFMOD',kb)[1]
R,r=run('first','say("x") reaper.Main_OnCommand(reaper.NamedCommandLookup("%s"),0)'%cmd,2); w=[x for x in R.windows() if 'ReaFMOD requires' in str(x)]; print(w); check('tells about ReaImGui',len(w),1); R.kill()
shutil.copy2(RS/'UserPlugins/reaper_imgui-x64.dll',CFG/'UserPlugins'); API='Scripts/ReaTeam Extensions/API'; (CFG/API).mkdir(parents=True); shutil.copy2(RS/API/'imgui.lua',CFG/API) # what ReaPack installs for ReaImGui
p=fresh(v,'ReaPack'); proc,_=launch(v,p,60)
try:
    R,r=run('second','say("x") reaper.Main_OnCommand(reaper.NamedCommandLookup("%s"),0)'%cmd,7,True); t=[x[0] for x in R.titles()]; print(t); check('window opens',any(x=='ReaFMOD' for x in t)); check('and is connected',connected()); capture(R.pid,'ReaFMOD',str(LAB/'out/reapack.png'))
finally: R.kill(); proc.kill(); done()
