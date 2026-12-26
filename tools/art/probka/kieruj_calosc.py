"""Liczy na karcie wszystkie budynki: lato i zima. Mozna zamknac okno i wlaczyc ponownie, zacznie tam, gdzie skonczyl."""
import glob,json,os,subprocess,sys,time,zipfile
H=os.path.dirname(os.path.abspath(__file__));OUT=os.path.join(H,'dom');os.makedirs(OUT,exist_ok=True)
import bpy
try:            # komputer nie zasnie w trakcie liczenia (ekran moze zgasnac)
    import ctypes;ctypes.windll.kernel32.SetThreadExecutionState(0x80000001)
except Exception:pass
EXE=[bpy.app.binary_path,'-b','--factory-startup','-P',os.path.join(H,'domy2.py'),'--'] if bpy.app.binary_path else [sys.executable,os.path.join(H,'domy2.py')]
GR={'A':('Skolyszyn i wazne miejsca','12'),'B':('Jaslo','8'),'C':('wsie','8')};F=sorted(glob.glob(os.path.join(H,'dane','*.json')));ID={f:list(json.load(open(f))) for f in F};ALL=sum(map(len,ID.values()))
def ready():return {n[:-6] for n in os.listdir(OUT) if n.endswith('_m.png')}
def czas(s):return '%d godz. %02d min'%(s//3600,s%3600//60) if s>=3600 else '%d min'%max(1,s//60)
fl=getattr(subprocess,'BELOW_NORMAL_PRIORITY_CLASS',0);have=ready();T0=time.time();K0=len(have)
print('>>> Obrazkow do policzenia:',ALL-K0,'z',ALL,flush=True)
def pakuj(g):
    """Wyniki grupy w paczkach do 330 MB."""
    ids=[i for f in F if os.path.basename(f)[0]==g for i in ID[f]];kon=os.path.join(H,'wynik_%s_gotowe.txt'%g)
    if os.path.exists(kon):return
    h=ready();nr=0;z=None;rozm=0
    print('>>> Pakuje: %s...'%GR[g][0],flush=True)
    for i in ids:
        if i not in h:continue
        fs=[os.path.join(OUT,i+e) for e in('.json','.png','_m.png')];s=sum(map(os.path.getsize,fs))
        if z is None or rozm+s>330e6:
            if z:z.close()
            nr+=1;rozm=0;z=zipfile.ZipFile(os.path.join(H,'wynik_%s_%02d.zip'%(g,nr)),'w',zipfile.ZIP_STORED)
        for p in fs:z.write(p,os.path.basename(p))
        rozm+=s
    if z:z.close()
    open(kon,'w').write('%d paczek, %d obrazkow z %d'%(nr,len([i for i in ids if i in h]),len(ids)))
try:N=int(open(os.path.join(H,'ile_naraz.txt')).read())      # ile czesci liczyc naraz; mozna zmienic w pliku w trakcie
except Exception:N=5
def ile():
    try:return max(1,min(8,int(open(os.path.join(H,'ile_naraz.txt')).read())))
    except Exception:return N
def start(f):
    n=os.path.basename(f)[:-5];log=open(os.path.join(H,'log_%s.txt'%n),'w');kw={'creationflags':fl} if fl else {}
    return subprocess.Popen(EXE+[f],stdout=log,stderr=subprocess.STDOUT,env={**os.environ,'PX':GR[n[0]][1],'PROBKI':os.environ.get('PROBKI') or '40'},**kw),log
kolej=[f for g in GR for f in F if os.path.basename(f)[0]==g and set(ID[f])-have];ruch={};proby={};last=0;probki=[(T0,K0)]
while kolej or ruch:
    for f,(p,log) in list(ruch.items()):
        if p.poll() is None:continue
        log.close();del ruch[f];have=ready()
        if set(ID[f])-have and proby[f]<2:kolej.insert(0,f)
        for g in GR:
            if not any(os.path.basename(q)[0]==g for q in kolej+list(ruch)):pakuj(g)
    while kolej and len(ruch)<ile():
        f=kolej.pop(0);proby[f]=proby.get(f,0)+1;ruch[f]=start(f);time.sleep(2)
    if time.time()-last>15 and ruch:
        last=time.time();k=len(ready());probki=[q for q in probki if last-q[0]<900][-60:]+[(last,k)];t,m=last-probki[0][0],k-probki[0][1];n=os.path.basename(min(ruch))
        print('>>> %5.1f%%   %d z %d   %s, naraz: %d   zostalo ok. %s'%(100*k/ALL,k,ALL,GR[n[0]][0],len(ruch),czas(t/m*(ALL-k)) if m>150 else 'licze...'),flush=True)
    time.sleep(.5)
for g in GR:pakuj(g)
json.dump({'sekundy':round(time.time()-T0),'ile':len(ready())-K0},open(os.path.join(H,'czasy.json'),'w'));k=len(ready())
print('>>> GOTOWE. Obrazkow: %d. Nieudane: %d. Czas: %s'%(k,ALL-k,czas(time.time()-T0)),flush=True)
