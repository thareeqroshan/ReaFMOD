"""python run.py <test> [args]   e.g.  python run.py app_first 2.04.01
Runs one lab test with the user's FMOD settings snapshotted and restored afterwards.
Refuses to start while any FMOD Studio is open: tests need port 3663 and restore its settings."""
import sys, os, shutil, tempfile, pathlib, subprocess, runpy, contextlib
LAB=pathlib.Path(__file__).resolve().parent; U=pathlib.Path(os.environ['LOCALAPPDATA'])/'FMOD Studio'
def running(): return 'fmodstudio' in subprocess.run(['tasklist'],capture_output=True,text=True).stdout.lower().replace(' ','')
@contextlib.contextmanager
def guard():
    if running(): sys.exit('FMOD Studio is open. Close it first; the lab will not touch a live session.')
    tmp=pathlib.Path(tempfile.mkdtemp(prefix='reafmod-guard-')); shutil.copytree(U/'Settings',tmp/'Settings'); before={d:{x.name for x in (U/d).iterdir()} for d in ('UnsavedProjects','Logs')}
    try: yield
    finally:
        for f in (tmp/'Settings').iterdir(): shutil.copy2(f,U/'Settings'/f.name)
        for d,names in before.items():
            for x in (U/d).iterdir():
                if x.name not in names: shutil.rmtree(x,ignore_errors=True) if x.is_dir() else x.unlink(missing_ok=True)
        shutil.rmtree(tmp,ignore_errors=True); print('[guard] FMOD settings restored')
def setup():
    """Isolated REAPER config: reuse the user's plugin cache so nothing is rescanned."""
    cfg=LAB/'reaper/cfg'; R=pathlib.Path(os.environ['APPDATA'])/'REAPER'
    (LAB/'out').mkdir(exist_ok=True)
    api='Scripts/ReaTeam Extensions/API/imgui.lua'; (cfg/api).parent.mkdir(parents=True,exist_ok=True)
    if (R/api).exists(): shutil.copy2(R/api,cfg/api)
    if (cfg/'reaper.ini').exists(): return
    (cfg/'UserPlugins').mkdir(parents=True,exist_ok=True)
    for n in ('reaper-vstplugins64.ini','reaper-clap-win64.ini'):
        if (R/n).exists(): shutil.copy2(R/n,cfg/n)
    for n in ('reaper_imgui-x64.dll','reaper_js_ReaScriptAPI64.dll','reaper_sws-x64.dll'):
        if (R/'UserPlugins'/n).exists(): shutil.copy2(R/'UserPlugins'/n,cfg/'UserPlugins'/n)
    vst=next((l for l in (R/'REAPER.ini').read_text(encoding='utf-8',errors='replace').splitlines() if l.lower().startswith('vstpath64=')),'')
    (cfg/'reaper.ini').write_text('[REAPER]\nverchk=0\nsplash=0\nloadlastproj=0\nmultinst=1\n%s\n[audioconfig]\nmode=4\n'%vst)
if __name__=='__main__':
    if len(sys.argv)<2: sys.exit(__doc__+'\n\ntests: '+', '.join(sorted(f.stem for f in (LAB/'cases').glob('*.py'))))
    sys.path.insert(0,str(LAB)); os.chdir(LAB); name=sys.argv[1]
    with guard():
        setup(); sys.argv=[name]+sys.argv[2:]; runpy.run_path(str(LAB/'cases'/(name+'.py')),run_name='__main__')
