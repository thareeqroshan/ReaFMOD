"""What ReaFMOD does while FMOD Studio starts, opens another project or hangs. Uses a stand-in for FMOD on port 3664 and a hidden REAPER,
so it never touches an FMOD that is open. python unit/connection.py [folder with another version of lib] [--window] [--picture: on the real desktop, off-screen]"""
import sys, pathlib, json, re, shutil, socket, threading, time, os
T=pathlib.Path(__file__).resolve().parents[1]; sys.path.insert(0,str(T)); os.chdir(T)
from reaperlab import Reaper, capture; import applab; from applab import check, done, SETUP
args=[x for x in sys.argv[1:] if not x.startswith('--')]; WINDOW='--window' in sys.argv; SRC=pathlib.Path(args[0]) if args else T.parent/'ReaFMOD/lib'
class FMOD(threading.Thread):
    """Answers like the Script Server. script = what ReaFMOD installed; opening a project throws it away."""
    def __init__(s): super().__init__(daemon=True); s.project=''; s.script=None; s.hang=False; s.asked=0; s.buf={}; s.l=socket.create_server(('127.0.0.1',3664)); s.start()
    def open(s,p): s.project=p; s.script=None; s.buf={}
    def run(s):
        while True: c,_=s.l.accept(); c.sendall(b'log(): Connected\0'); threading.Thread(target=s.serve,args=(c,),daemon=True).start()
    def serve(s,c):
        while True:
            try: d=c.recv(1<<20)
            except OSError: return
            if not d: return
            while s.hang: time.sleep(.05)
            s.asked+=1
            try: r='out(): '+s.eval(d.decode())
            except KeyError: r='error(): ReferenceError: __reafmod is not defined'
            c.sendall(r.encode()+b'\0')
    def need(s):
        if s.script is None: raise KeyError
    def eval(s,js):
        js=re.sub(r'__reafmod_\w+','__reafmod',js) # every window has its own name
        m=re.match(r"typeof __reafmod==='undefined'\?'gone':(.*)$",js,re.S)
        if m:
            if s.script is None: return 'gone'
            js=m[1]
        if js.startswith("typeof __reafmod==='undefined'?''"): return s.script or ''
        if js.startswith('globalThis.__reafmod='): s.script='?'; s.buf={}; return 'ok'
        s.need(); m=re.match(r'__reafmod\.put\((".*?"),(\d+),(.*)\)$',js,re.S)
        if m: s.buf.setdefault(json.loads(m[1]),{})[int(m[2])]=json.loads(m[3]); return 'ok'
        if js.startswith('(0,eval)'): s.script=re.search(r"version: '(\w+)'",''.join(s.buf['source'][i] for i in sorted(s.buf['source'])))[1]; return 'ready'
        name=re.match(r'__reafmod\.call\("(\w+)"',js)[1]; job=json.loads(''.join(v for _,v in sorted(s.buf.pop('job').items()))); return json.dumps(getattr(s,'do_'+name)(job))
    def do_hello(s,j): return dict(project=s.project,id='{1}',assets='C:/none',version='2.3.13')
    def do_types(s,j): return {'Event':{'root':True},'EventSound':{'inst':True,'aims':'Event'},'NamedMarker':{'logic':'marker'},'LoopRegion':{'logic':'region'},'ParameterCondition':{},'MixerGroup':{'root':True},'GroupTrack':{'track':True},'SingleSound':{'inst':True,'files':'one'},'MultiSound':{'inst':True,'files':'many'}}
    def do_menu(s,j): return dict(inside=['GroupTrack','MultiSound','SingleSound'] if j['type'] else ['Event','MixerGroup'],set=[['volume','Double','0',True]],links=[])
    def do_folders(s,j): return dict(all=['Player','Player/Steps','UI'],selected='Player/Steps')
    def do_choices(s,j): return []
    def do_look(s,j):
        out=dict(events={},nodes={},problems=[],bad={},shared=[])
        def go(n,top):
            old=n['n']=='Player/Steps/jump' if 'n' in n else False; new=top and n['n'].split('/')[0] not in ('Player','UI','Music') and '/' in n['n']
            out['nodes'][n['k']]=dict(s='same' if old else 'new',path=n.get('n'),folder=new)
            if top: out['events'][n['k']]=dict(state='old' if old else 'new',path=n['n'],newFolder=new)
            for c in n.get('in') or []: go(c,False)
        for n in j['nodes']: go(n,True)
        return out
W=T/'reaper/mock'; shutil.rmtree(W,ignore_errors=True); W.mkdir(parents=True); shutil.copytree(SRC,W/'lib'); b=W/'lib/bridge.eel'; s=b.read_text(encoding='utf-8'); assert s.count(', 3663,')==1; b.write_text(s.replace(', 3663,',', 3664,'),encoding='utf-8')
import math,array,wave; w=wave.open(str(W/'s.wav'),'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(48000); w.writeframes(array.array('h',[int(12000*math.cos(2*math.pi*400*i/48000)) for i in range(12000)]).tobytes()); w.close()
for n in ('ReaFMOD lists.json','ReaFMOD types.json'): (T/'reaper/cfg'/n).unlink(missing_ok=True) # the very first start
(T/'reaper/drive.cfg').write_text('%s\n%s\n%s\n'%(str(W).replace('\\','/'),str(W/'lib').replace('\\','/'),'window' if WINDOW else ''))
R=Reaper(str(T/'reaper/drive.lua'),visible='--picture' in sys.argv); n=0
def lua(code,timeout=40):
    global n; n+=1; t=W/'tmpc'; t.write_text(code,encoding='utf-8'); os.replace(t,W/('cmd%d.lua'%n)); r=R.wait_file(W/('out%d.json'%n),timeout)
    try: j=json.loads(r)
    except ValueError: raise RuntimeError(r[:1500])
    if 'error' in j: raise RuntimeError(j['error'][:1500])
    return j.get('v')
def shot(name): '--picture' in sys.argv and (lua('HEIGHT=440'),time.sleep(.6),print(name,picture(name)))
def picture(name): return capture(R.pid,'ReaFMOD',str(T/'out'/(name+'.png')))
NOW='return {C.fmod and C.fmod.name or "-",(C.menu("Event") and C.menu("")) and "lists" or "no lists",(select(2,C.link()))}'
try:
    lua('WAV="%s/" %s'%(str(W).replace('\\','/'),SETUP),60); lua('track("Hero",{1,3.1}) region("jump",1,2) region("land",3,4) matrix() settings("$region",8,3) C.load()')
    check('does not say that FMOD is closed before it can know',lua('return (select(2,C.link()))'),'Connecting to FMOD Studio…'); shot('link-0')
    time.sleep(4); check('FMOD is not open',lua(NOW),['-','no lists','FMOD Studio is not open']); shot('link-1')
    F=FMOD(); lua('wait(function() return C.fmod end)'); time.sleep(1.5); r=lua(NOW); check('the lists of + Add are there before anybody presses it',r[1:],['lists','Connected, but this FMOD project is not saved yet'])
    shot('link-2'); lua('C.load()'); F.open('D:/Game/Real.fspro'); time.sleep(5); check('FMOD finishes opening the project: ReaFMOD follows',lua(NOW),['Real','lists','Connected to Real'])
    shot('link-4'); a=F.asked; time.sleep(4); print('questions in 4 quiet seconds:',F.asked-a); check('does not keep FMOD busy',F.asked-a<12)
    F.open('D:/Game/Other.fspro'); time.sleep(5); check('another project',lua(NOW)[0],'Other')
    F.hang=True; time.sleep(12); shot('link-3'); check('FMOD hangs: says what to do',lua(NOW)[2],'FMOD Studio is busy')
    F.hang=False; time.sleep(4); check('and goes on by itself',lua(NOW),['Other','lists','Connected to Other'])
    check('folder and row together',lua('C.folder.v="Player" C.rows[1].v="$region" settle() local o={} for i,x in ipairs(C.nodes) do o[i]=x.n end return o'),['Player/jump','Player/land'])
    check('the folder is stored in the project',lua('C.save() C.folder.v="" C.load() return C.folder.v'),'Player')
    if WINDOW:
        lua('press("+ Add")'); time.sleep(.5); lua('press("×",2)'); lua('U.show(C.folder)'); time.sleep(1); lua('press("UI")'); check('chose a folder from the list',lua('return C.folder.v'),'UI'); lua('fill("Event Folder","New/Place")'); lua('settle()'); check('typed a new folder',lua('return {C.nodes[1].n,C.look.events[C.nodes[1].k].newFolder}'),['New/Place/jump',True])
        lua('C.folder.v="" C.rows={C.row("Event","Event",""),C.row("Event","Event","x",{C.row("EventSound","Event Instrument","")})} settle()'); check('the row with a problem is marked',lua('return {C.rows[1].bad,C.rows[2].bad==nil,C.rows[2].rows[1].bad~=nil,#C.problems}'),['empty',True,True,2])
        if '--picture' in sys.argv:
            shot('state-problem'); BIG='C.folder.v="Music" C.rows={C.row("Event","Event","Level",{C.row("GroupTrack","Audio Track","$track",{C.row("set:volume","Volume","-6")}),C.row("LoopRegion","Loop Region","$region",{C.row("ParameterCondition","Parameter Condition","Section = $region")}),C.row("NamedMarker","Destination Marker","$marker"),C.row("set:maxVoices","Max Instances","3"),C.row("link:banks","Bank","Music",nil,"Bank")}),C.row("MixerGroup","Group Bus","SFX")} settle()'
            lua('HEIGHT=760 NEAR=3 '+BIG); time.sleep(.6); print(picture('state-big')); lua('WIDTH=480 NEAR=nil'); time.sleep(.6); print(picture('state-narrow')); lua('WIDTH=nil C.folder.v="" C.rows={C.row("Event","Event","$region")} settings("",32,4) C.changed()'); time.sleep(2); shot('state-nofiles'); lua('settings("$region",8,3) C.changed()'); time.sleep(1)
            for name,code in (('folder-1','C.folder.v="" C.changed() settle()'),('folder-2','U.show(C.folder) PAUSE()'),('folder-3','press("Player/Steps") settle()'),('folder-4','press("+ Add") PAUSE()')): lua('function PAUSE() local t=reaper.time_precise() wait(function() return reaper.time_precise()-t>.8 end) end HEIGHT=520 '+code+' PAUSE()'); print(name,picture(name)); name=='folder-2' and print('list',capture(R.pid,'',str(T/'out/folder-list.png')))
            lua('C.status={text="2 events updated. Save the project in FMOD to keep it."}'); time.sleep(.5); print(picture('state-done'))
finally: R.kill(); done()
