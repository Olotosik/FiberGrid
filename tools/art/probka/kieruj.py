"""Liczy probke na karcie: drzewa, domy latem, domy zima. Mozna przerwac i wlaczyc ponownie."""
import glob,json,os,subprocess,sys,time,zipfile
H=os.path.dirname(os.path.abspath(__file__));OUT=os.path.join(H,'dom');os.makedirs(OUT,exist_ok=True)
import bpy
EXE=[bpy.app.binary_path,'-b','--factory-startup','-P',os.path.join(H,'domy2.py'),'--'] if bpy.app.binary_path else [sys.executable,os.path.join(H,'domy2.py')]
F=sorted(glob.glob(os.path.join(H,'dane','*.json')));ID={f:list(json.load(open(f))) for f in F};ALL=sum(map(len,ID.values()))
def ready():return {n[:-6] for n in os.listdir(OUT) if n.endswith('_m.png')}
CZ=os.path.join(H,'czasy.json');cz=json.load(open(CZ)) if os.path.exists(CZ) else {};fl=getattr(subprocess,'BELOW_NORMAL_PRIORITY_CLASS',0)
print('>>> Obrazkow do policzenia:',ALL-len(ready()),'z',ALL,flush=True)
for f in F:
    n=os.path.basename(f)[2:-5];ile=len([i for i in ID[f] if i not in ready()])
    if not ile:continue
    t=time.time();p=subprocess.Popen(EXE+[f],stdout=open(os.path.join(H,'log.txt'),'w'),stderr=subprocess.STDOUT,creationflags=fl) if fl else subprocess.Popen(EXE+[f],stdout=open(os.path.join(H,'log.txt'),'w'),stderr=subprocess.STDOUT);last=0
    while p.poll() is None:
        if time.time()-last>5:last=time.time();k=len(ready());print('>>> %5.1f%%   %d z %d   (%s, %d s)'%(100*k/ALL,k,ALL,n,time.time()-t),flush=True)
        time.sleep(.5)
    cz[n]={'sekundy':round(time.time()-t,1),'ile':ile};json.dump(cz,open(CZ,'w'));print('>>> %s: %d s'%(n,time.time()-t),flush=True)
have=ready();miss=ALL-len(have);print('>>> Pakuje wyniki...',flush=True)
with zipfile.ZipFile(os.path.join(H,'wynik_probka.zip'),'w',zipfile.ZIP_STORED) as z:
    for i in sorted(have):
        for e in('.json','.png','_m.png'):z.write(os.path.join(OUT,i+e),i+e)
    z.write(CZ,'czasy.json')
    if os.path.exists(os.path.join(H,'bledy.txt')):z.write(os.path.join(H,'bledy.txt'),'bledy.txt')
print('>>> GOTOWE. Obrazkow: %d. Nieudane: %d'%(len(have),miss),flush=True)
