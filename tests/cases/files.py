"""Only files that changed are written and read by FMOD again, which keeps Perforce and Git quiet. argv: version"""
import sys; from applab import *; a=App(sys.argv[1],'Files'); print('=====',sys.argv[1])
def render(): r=a.lua('return render()',120); a.lua('settle()'); return [r.get('problems',r),r.get('byHand'),r.get('gone')]
FINE=[{},{},{}]
try:
    a.lua('for i,n in ipairs{"grass","stone"} do track(n,{1,3}) end for i=0,1 do region("step",1+i*2,1.5+i*2,i+1) end matrix() settings("$track_$region_$regionnumber",8,3) C.load() ready()')
    a.lua('C.rows={C.row("Event","Files",{C.row("GroupTrack","$track")})} settle()'); check('rendered',render(),FINE); a.js('return P.save()'); meta=a.proj.parent/'Metadata'/'AudioFile'
    for f in meta.glob('*.xml'): os.utime(f,(1e9,1e9))
    old=lambda: sum(f.stat().st_mtime<1.1e9 for f in meta.glob('*.xml')); n=old(); check('rendered again',render(),FINE); a.js('return P.save()'); check('FMOD did not write them again',(old(),n>=4),(n,True))
    a.lua('for i=0,2 do reaper.DeleteProjectMarkerByIndex(0,0) end region("step",1,1.5,1) region("step",3,3.7,2) matrix() C.changed() settle()'); check('rendered',render(),FINE); check('a longer file is read again',a.js('return M.AudioFile.findInstances().filter(function(x){return /grass_step/.test(x.assetPath)}).map(function(x){return +x.length.toFixed(2)}).sort()'),[.5,.7])
    print('-- a region without a sound'); a.lua('for i=0,2 do reaper.DeleteProjectMarkerByIndex(0,0) end region("quiet",10,10.5,1) matrix() C.rows={C.row("Event","$region",{C.row("GroupTrack","$track")})} C.changed() settle()'); check('its silent file stays whole',[render(),[[g[0],g[1][0][1:3]] for g in dict(a.tree())['quiet']]],[FINE,[['grass',[0,.5]],['stone',[0,.5]]]])
    check('bank build',a.build(),0)
finally: a.close(); done()
