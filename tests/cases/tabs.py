"""Two project tabs in REAPER: the rows and what ReaFMOD remembers stay in the project they belong to, also when somebody goes to the other tab while FMOD is working. argv: version"""
import sys; from applab import *; a=App(sys.argv[1],'Tabs'); print('=====',sys.argv[1])
def kept(p): return a.lua('local function get(k) local ok,s=reaper.GetProjExtState(%s,"ReaFMOD",k) return ok>0 and s~="" and json.decode(s) or nil end local s,l=get("rows"),get("links") local n=0 for _,m in pairs(l or {}) do for _ in pairs(m) do n=n+1 end end return {s and s.rows[1].v,n>0}'%p)
def count(): return a.js('return M.Event.findInstances().length')
def shown(): return a.lua('return C.rows[1].v')
def go(p): a.lua('reaper.SelectProjectInstance(%s) settle()'%p)
START='RES=nil C.render(function(x) RES=x end) '
END=' wait(function() return not C.busy end,100) settle() return C.status and C.status.text or ""'
try:
    a.lua('json=require "json" ONE=reaper.EnumProjects(-1) track("steps",{1,3,5}) for i,n in ipairs{"a","b","c"} do region(n,i*2-1,i*2-.5,i) end matrix() settings("one_$region",8,3) C.load() ready() C.rows={Event("First/$region",Timeline(Track("Audio 1",Multi(""))))} C.save() settle()')
    a.lua('reaper.Main_OnCommand(40859,0) TWO=reaper.EnumProjects(-1) track("other",{1}) region("x",1,1.5,1) matrix() settings("two_$region",8,3) settle() C.rows={Event("Second",Timeline(Track("Audio 1",Multi(""))))} C.save() settle()')
    check('two tabs, each with its own rows',[kept('ONE'),kept('TWO')],[['First/$region',False],['Second',False]]); go('ONE'); check('the window follows the tab',shown(),'First/$region')
    print('-- to the other tab while FMOD builds'); print(a.lua(START+'wait(function() return (C.progress or ""):find("^Updating event") end) reaper.SelectProjectInstance(TWO)'+END,120))
    check('three events',count(),3); check('the other project keeps its rows and gets no memory',kept('TWO'),['Second',False]); check('the first one remembers what was made',kept('ONE'),['First/$region',True]); check('the window shows the rows of the tab in front',shown(),'Second'); check('and what they would do',a.lua('return C.expect()'),'1 new event')
    go('ONE'); check('back again: the events are found, nothing is new',a.lua('return C.expect()'),'3 events updated')
    print('-- to the other tab before REAPER renders'); a.lua('settings("late_$region",8,3) C.rows={Event("Late/$region",Timeline(Track("Audio 1",Multi(""))))} C.save() settle()'); s=a.lua(START+'wait(function() return C.busy end) reaper.SelectProjectInstance(TWO)'+END,120); print(s); check('it stops and says so',s,'The active REAPER project has changed. Rendering was canceled.'); check('really',count(),3); check('both rows are as they were',[kept('ONE')[0],kept('TWO')[0]],['Late/$region','Second'])
    print('-- typed, and at once to the other tab'); go('ONE'); a.lua('C.rows[1].v="Typed/$region" C.unsaved=true reaper.SelectProjectInstance(TWO) settle()'); check('saved where it was typed',[kept('ONE')[0],kept('TWO')[0]],['Typed/$region','Second'])
    print('-- the tab is closed while FMOD builds'); go('ONE'); s=a.lua('local file=reaper.GetResourcePath().."/tabs.rpp" '+START+'wait(function() return (C.progress or ""):find("^Updating event") end) reaper.Main_SaveProjectEx(ONE,file,8) reaper.Main_OnCommand(40860,0) CLOSED=not reaper.ValidatePtr(ONE,"ReaProject*") os.remove(file)'+END,120); print(s); check('it is closed',a.lua('return CLOSED'),True); check('no mistake in ReaFMOD, and no message about the other project',[a.lua('return {RES.new,#RES.problems}'),s],[[3,0],'']); check('the other project is as it was',kept('TWO'),['Second',False])
    check('no problems',a.lua('return render()',120).get('problems'),{}); check('and it still renders',[count(),kept('TWO')],[7,['Second',True]]); check('bank build',a.build(),0)
finally: a.close(); done()
