"""Starts ReaFMOD.lua itself, the file a user runs, and looks at the window. Real desktop. argv: version"""
import sys; from fmodlab import *; from reaperlab import *; from applab import connected
if idle()<300 and '--now' not in sys.argv: sys.exit('Someone is using this PC. Try later, or add --now.')
v=sys.argv[1]; p=fresh(v,'Entry'); proc,_=launch(v,p,60); R=Reaper(str(LAB.parent/'ReaFMOD/ReaFMOD.lua'),visible=True)
try:
    time.sleep(6); t=R.titles(); print(t); names=[x[0] for x in t]
    print('window:','ReaFMOD' in names,'connected to the project:',connected()); print('error boxes:',[n for n in names if 'rror' in n]); print(capture(R.pid,'ReaFMOD',str(LAB/'out/entry.png')))
finally: R.kill(); proc.kill()
