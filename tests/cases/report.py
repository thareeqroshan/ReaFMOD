"""A report for GitHub from the Help menu: what is in it, what is not, and the address the browser gets. The browser is not opened. Real desktop, off-screen. argv: version"""
import sys, urllib.parse; from applab import *; from reaperlab import idle
if idle()<300 and '--now' not in sys.argv: sys.exit('Someone is using this PC. Try later, or add --now.')
a=App(sys.argv[1],'Report',window=True); PAUSE='local t=reaper.time_precise() wait(function() return reaper.time_precise()-t>.6 end) '; TAB=0x09
def opened(): # the title and the text GitHub would show
    s=a.lua('local s=OPENED OPENED=nil return s'); u=re.search(r'https://[^"]*',s)[0]; q=urllib.parse.parse_qs(urllib.parse.urlparse(u).query); return u,q['title'][0],q['body'][0]
def start(what): a.lua('KEYS=true press("Help")'); a.lua(PAUSE+'press("%s")'%what); a.lua(PAUSE)
import re
try:
    a.lua('for i,n in ipairs{"grass","stone"} do track(n,{1,3}) end for i=0,1 do region("step",1+i*2,1.5+i*2,i+1) end matrix() settings("$track_$region_$regionnumber",8,3) C.load() ready() C.rows={Event("Player/$region",Timeline(Track("$track",Multi(""))))} settle() reaper.CF_ShellExecute=nil reaper.ExecProcess=function(s) OPENED=s end')
    a.lua('KEYS=true press("Help")'); a.lua(PAUSE); a.shot('r_help',True)
    a.lua('press("Report a problem…")'); a.lua(PAUSE); a.shot('r_empty')
    a.keys('Render stops with a & b #1',TAB,'I pressed Render to FMOD with four files, and the second one was missing in the event. '*2); a.lua(PAUSE); a.shot('r_problem')
    a.lua('press("Continue on GitHub")'); a.lua(PAUSE); a.shot('r_sent'); url,title,body=opened(); print(len(url),title); print(body)
    check('the title',title,'Render stops with a & b #1'); check('the text, in one line',body.split('\n')[0],('I pressed Render to FMOD with four files, and the second one was missing in the event. '*2).strip())
    check('versions and log, and nothing else',re.findall(r'\*\*(.*?)\*\*',body),['Versions','Log']); check('no names of mine',[x for x in ('grass','Player','step') if x in body],[])
    check('all versions',[bool(re.search(x,body)) for x in (r'ReaFMOD \d+\.\d+\.\d+\n',r'REAPER 7\.',r'ReaImGui 0\.\d+',r'FMOD Studio '+re.escape(sys.argv[1]))],[True]*4)
    check('the preview has what is attached, not what was typed',a.lua('local s=require"report".make("Title","Typed",{Versions=true}) return tostring(s:find("^%*%*Versions")==1 and not s:find("Typed"))'),'true')
    a.lua('press("Close")'); start('Request a feature…'); a.keys('Pan'); a.lua('press("Rows") press("File names") press("Render settings")'); a.lua(PAUSE); a.shot('r_feature'); a.lua('press("Continue on GitHub")'); url,title,body=opened(); print(body)
    check('what was chosen',re.findall(r'\*\*(.*?)\*\*',body),['Versions','Rows','Render settings','File names']); check('the rows',re.search(r'\*\*Rows\*\*\n```text\n(.*?)\n```',body,re.S)[1].split('\n'),['Event                       Player/$region','  Timeline','    Audio Track             $track','      Multi Instrument'])
    a.lua('press("Close")'); a.lua('HOME=(os.getenv("USERPROFILE")):gsub("\\\\","/") for i=1,300 do C.log[#C.log+1]=i.." "..HOME.."/Sounds/step.wav is read-only" end'); start('Report a problem…'); a.keys('Long log'); a.lua(PAUSE); a.shot('r_long'); a.lua('press("Continue on GitHub")'); url,title,body=opened()
    check('short enough for GitHub',(len(url)<=4400,len(url)>4000),(True,True)); check('it says what is left out, and has the last line',(bool(re.search(r'\(\d+ earlier lines omitted\)',body)),'300 ~/Sounds/step.wav' in body),(True,True)); check('not the name of the person',os.environ['USERPROFILE'].split('\\')[-1].lower() in body.lower(),False)
    a.lua('press("Close")')
    print('-- a mistake in ReaFMOD'); a.lua('local s=require"session" s.wildcards=nil C.changed()'); a.lua(PAUSE+PAUSE.replace('local t','t')); a.shot('r_mistake'); a.lua('press("Report…")'); a.lua(PAUSE); a.shot('r_mistake_form'); a.lua('press("Continue on GitHub")'); url,title,body=opened(); print(title); print(body)
    check('the title says what',title,'attempt to index a nil value'); check('and the log where',bool(re.search(r'core\.lua:\d+',body)))
    a.lua('press("Close") require("session").wildcards={} C.changed() WIDTH=480 HEIGHT=560'); start('Report a problem…'); a.keys('Narrow',TAB,'A long line that has to go on in the next one, because this window is narrow.'); a.lua(PAUSE); a.shot('r_narrow'); check('nothing is lost when a line breaks',a.lua('press("Continue on GitHub") return 1') and opened()[2].split('\n')[0],'A long line that has to go on in the next one, because this window is narrow.')
finally: a.close(); done()
