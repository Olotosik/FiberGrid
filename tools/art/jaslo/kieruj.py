"""Uruchamia kilka Blenderow naraz i pokazuje postep. Mozna przerwac i wlaczyc ponownie: zrobione domy zostaja."""
import glob,json,os,subprocess,sys,time,zipfile
H=os.path.dirname(os.path.abspath(__file__))
try:
    import bpy;EXE=[bpy.app.binary_path,'-b','--factory-startup','-P',os.path.join(H,'domy.py'),'--'] if bpy.app.binary_path else [sys.executable,os.path.join(H,'domy.py')]
except ImportError:EXE=[sys.executable,os.path.join(H,'domy.py')]
OUT=os.path.join(H,'dom');os.makedirs(OUT,exist_ok=True)
files=sorted(glob.glob(os.path.join(H,'dane','*.json')))
if os.environ.get('TEST'):files=files[:int(os.environ['TEST'])]
ids={f:list(json.load(open(f))) for f in files};ALL=sum(map(len,ids.values()))
def ready():return {n[:-6] for n in os.listdir(OUT) if n.endswith('_m.png')}
N=int(os.environ.get('ILE') or 3)
have=ready();start=len(have);todo=[f for f in files if any(i not in have for i in ids[f])];run=[];t0=time.time();last=0
for z in glob.glob(os.path.join(H,'arkusz_*')):
    try:os.remove(z)
    except OSError:pass
print('>>> Domow:',ALL,' gotowe wczesniej:',start,' procesow:',N,flush=True)
flags=getattr(subprocess,'BELOW_NORMAL_PRIORITY_CLASS',0)
while todo or run:
    run=[p for p in run if p.poll() is None]
    while todo and len(run)<N:
        run.append(subprocess.Popen(EXE+[todo.pop(0)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,creationflags=flags) if flags else subprocess.Popen(EXE+[todo.pop(0)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL))
    if time.time()-last>10:
        last=time.time();k=len(ready());d=k-start;left=(ALL-k)*(time.time()-t0)/d/60 if d>20 else None
        print('>>> %5.1f%%   %d z %d%s'%(100*k/ALL,k,ALL,'   zostalo ok. %d min'%(left+1) if left is not None else '   licze czas...'),flush=True)
    time.sleep(1)
have=ready();miss=ALL-len(have)
print('>>> Pakuje wyniki...',flush=True)
for z in glob.glob(os.path.join(H,'wynik_*.zip')):os.remove(z)
n=1;size=0;f=None;order=[i for q in files for i in ids[q] if i in have]
for i in order:
    p=[os.path.join(OUT,i+e) for e in('.json','.png','_m.png')];s=sum(map(os.path.getsize,p))
    if f is None or size+s>330e6:
        if f:f.close();n+=1
        f=zipfile.ZipFile(os.path.join(H,'wynik_%d.zip'%n),'w',zipfile.ZIP_STORED);size=0
    for q in p:f.write(q,os.path.basename(q))
    size+=s
if f:f.close()
print('>>> GOTOWE. Plikow z wynikami: %d. Nieudane domy: %d'%(n,miss),flush=True)
