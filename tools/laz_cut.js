// Dziala w przegladarce: z arkusza LAZ zostawia punkty przy budynkach. Czyta je potem tools/read_roofs.py (klasa Cut).
const KX=111320*Math.cos(49.7425*Math.PI/180),KY=111226;
function to2180(gx,gy){const lon=21.30+gx/KX,lat=49.77-gy/KY,r=Math.PI/180,a=6378137,f=1/298.257222101,e2=f*(2-f),ep=e2/(1-e2),p=lat*r,L=(lon-19)*r,s=Math.sin(p),c=Math.cos(p),t=Math.tan(p)**2,C=ep*c*c,N=a/Math.sqrt(1-e2*s*s),A=L*c;
const M=a*((1-e2/4-3*e2**2/64-5*e2**3/256)*p-(3*e2/8+3*e2**2/32+45*e2**3/1024)*Math.sin(2*p)+(15*e2**2/256+45*e2**3/1024)*Math.sin(4*p)-(35*e2**3/3072)*Math.sin(6*p));
return [500000+.9993*N*(A+(1-t+C)*A**3/6+(5-18*t+t*t+72*C-58*ep)*A**5/120),-5300000+.9993*(M+N*Math.sqrt(t)*(A*A/2+(5-t+9*C+4*C*C)*A**4/24+(61-58*t+t*t+600*C-330*ep)*A**6/720))];}
function rects(chunks){const o=[];for(const ch of chunks)for(const b of ch.b){let x0=1e9,y0=1e9,x1=0,y1=0;for(let i=0;i<b[4].length;i+=2){const [x,y]=to2180(b[4][i]/10,b[4][i+1]/10);x0=Math.min(x0,x);x1=Math.max(x1,x);y0=Math.min(y0,y);y1=Math.max(y1,y)}o.push([x0-5.5,y0-5.5,x1+5.5,y1+5.5])}return o}
function reduce(LP,buf,R){const d=new DataView(buf.buffer,buf.byteOffset),dbl=o=>d.getFloat64(o,true);
const pf=d.getUint8(104)&63,rl=d.getUint16(105,true),minor=d.getUint8(25);let n=d.getUint32(107,true);if(minor>=4&&!n)n=Number(d.getBigUint64(247,true));
const sx=dbl(131),sy=dbl(139),sz=dbl(147),ox=dbl(155),oy=dbl(163),oz=dbl(171),X1=dbl(179),X0=dbl(187),Y1=dbl(195),Y0=dbl(203),Z1=dbl(211),Z0=dbl(219);
const W=Math.ceil(X1-X0)+2,H=Math.ceil(Y1-Y0)+2,m=new Uint8Array(W*H);
for(const r of R){if(r[2]<X0||r[0]>X1||r[3]<Y0||r[1]>Y1)continue;for(let y=Math.max(0,Math.floor(r[1]-Y0));y<=Math.min(H-1,r[3]-Y0);y++)m.fill(1,y*W+Math.max(0,Math.floor(r[0]-X0)),y*W+Math.min(W-1,Math.floor(r[2]-X0))+1)}
const lz=new LP.LASZip(),p=LP._malloc(buf.length);LP.HEAPU8.set(buf,p);lz.open(p,buf.length);const q=LP._malloc(rl);
let cap=1<<20,k=0,A=new Uint16Array(cap*3),C=new Uint8Array(cap);const co=pf>=6?16:15,cm=pf>=6?255:31;
let dv=new DataView(LP.HEAPU8.buffer);const U=Math.max(X1-X0,Y1-Y0)<650?100:50,zb=Math.max(0,Math.floor(Z0));
for(let i=0;i<n;i++){lz.getPoint(q);if(dv.buffer!==LP.HEAPU8.buffer)dv=new DataView(LP.HEAPU8.buffer);
const c=dv.getUint8(q+co)&cm;if(c<1||c>6)continue;const x=dv.getInt32(q,true)*sx+ox-X0,y=dv.getInt32(q+4,true)*sy+oy-Y0;if(!m[Math.floor(y)*W+Math.floor(x)])continue;
if(k==cap){cap*=2;const a=new Uint16Array(cap*3);a.set(A);A=a;const b=new Uint8Array(cap);b.set(C);C=b}
const z=(dv.getInt32(q+8,true)*sz+oz-zb)*100;if(z<0||z>65534)continue;A[k*3]=Math.round(x*U);A[k*3+1]=Math.round(y*U);A[k*3+2]=Math.round(z);C[k++]=c}
lz.delete();LP._free(p);LP._free(q);
const idx=new Uint32Array(k),key=new Uint32Array(k),nb=Math.ceil(W/8);for(let i=0;i<k;i++)key[i]=Math.floor(A[i*3+1]/(8*U))*nb+Math.floor(A[i*3]/(8*U));
const cnt=new Uint32Array(nb*(Math.ceil(H/8)+1)+1);for(let i=0;i<k;i++)cnt[key[i]+1]++;for(let i=1;i<cnt.length;i++)cnt[i]+=cnt[i-1];for(let i=0;i<k;i++)idx[cnt[key[i]]++]=i;
const out=new Uint8Array(k*7),col=(j)=>{for(let i=0;i<k;i++){const v=A[idx[i]*3+j];out[j*2*k+i]=v&255;out[(j*2+1)*k+i]=v>>8}};col(0);col(1);col(2);for(let i=0;i<k;i++)out[6*k+i]=C[idx[i]];
return {head:{n:k,all:n,x0:X0,y0:Y0,x1:X1,y1:Y1,z0:zb,u:U,pf},out};}
