"""Paczka na karte: wszystkie budynki, lato i zima. A Skolyszyn i wazne miejsca (12 px/m), B Jaslo, C wsie (8 px/m)."""
import json,os,shutil,sys
B=json.load(open('/home/claude/raw/wszystkie7.json'));D=sys.argv[1];T='/home/claude/g3/tools/art/'
shutil.rmtree(D,ignore_errors=True);os.makedirs(D+'/dane')
for f in('probka/START.bat','probka/domy2.py','jaslo/domy.py','models.py','miejsca.py','miejsca2.py','miejsca3.py','miejsca4.py','miejsca5.py'):shutil.copy(T+f,D)
shutil.copy('/home/claude/raw/kieruj_calosc.py',D+'/kieruj.py')
G={'A':[],'B':[],'C':[]}
for i,b in B.items():
    m=str(b.get('miejsce') or '');g='A' if 'ostre' in b or b.get('r')==0 or m and 'budowa' not in m else 'B' if (b.get('r') or 0)>=5 else 'C'
    G[g].append((b['o'][0]//600,b['o'][1]//600,i))
n=0
for g,L in G.items():
    L.sort()
    for pora in('lato','zima'):
        for k in range(0,len(L),250):
            n+=1;json.dump({i+('z' if pora=='zima' else ''):{**B[i],'seed':int(i),**({'zima':1} if pora=='zima' else {})} for _,_,i in L[k:k+250]},open(f'{D}/dane/{g}_{pora}_{k//250+1:02d}.json','w'),separators=(',',':'))
print({g:len(L) for g,L in G.items()},'plikow',n)
