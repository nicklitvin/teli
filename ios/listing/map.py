# Draws the galaxy for the App Store pictures from the app's own map: python3 ios/listing/map.py FILES (see pictures.mjs)
import json,base64,struct,random,os,sys
from PIL import Image,ImageDraw,ImageFilter
HERE=os.path.dirname(os.path.abspath(__file__));T=os.path.join(HERE,'../../src/data/');OUT=os.path.join(sys.argv[1],'map');os.makedirs(OUT,exist_ok=True)
d=json.load(open(T+'map.json'));cat=json.load(open(T+'catalog.json'));b=base64.b64decode(d['points'])
P=[struct.unpack_from('<HHB',b,i*5) for i in range(d['n'])];P=[(x/65535,y/65535,h) for x,y,h in P]
HEX={"Action":0xF24822,"Adventure":0xFF8C1A,"Animation":0xFFC700,"Comedy":0xFF7262,"Crime":0x5551FF,"Documentary":0x8C8C8C,"Drama":0x0D99FF,"Family":0x0ACF83,"Fantasy":0xA259FF,"History":0xB07B4F,"Horror":0x9B2148,"Music":0xFF4FB8,"Musical":0xD96BE0,"Mystery":0x1ABCFE,"Reality":0xFFA629,"Romance":0xFF5C8A,"Sci-Fi":0x00B8A9,"Sports":0x14AE5C,"Thriller":0x4B3FB8,"War":0x7A8A3A,"Western":0xC9772F}
C=d['clusters'];rgb=lambda g:tuple((HEX.get(g,0x8e8e93)>>s)&255 for s in(16,8,0))
sx=sorted(p[0] for p in P);sy=sorted(p[1] for p in P);q=lambda s,f:s[int(len(s)*f)]
E=(q(sx,.01),q(sy,.01),q(sx,.99),q(sy,.99));
def draw(name,box,W,H,r,keep=lambda i:True,lit=lambda i:1,glow=16,ga=.8,big=0):
    S=2;im=Image.new('RGBA',(W*S,H*S));dr=ImageDraw.Draw(im);x0,y0,x1,y1=box;rnd=random.Random(3)
    idx=[i for i in range(len(P)) if x0<=P[i][0]<=x1 and y0<=P[i][1]<=y1 and keep(i)];idx.sort(key=lit)
    for i in idx:
        x,y,h=P[i];X=(x-x0)/(x1-x0)*W*S;Y=(y-y0)/(y1-y0)*H*S;R=r*S*(1+big*rnd.random()**6)*(.7+.7*rnd.random());c=rgb(C[h]['genre']);l=lit(i)
        c=tuple(min(255,int(v*1.0+30)) for v in c) if l else (110,112,150)
        dr.ellipse((X-R,Y-R,X+R,Y+R),fill=c+(int((150+rnd.random()*105) if l else 70),))
    im=im.resize((W,H),Image.LANCZOS)
    g=im.filter(ImageFilter.GaussianBlur(glow));a=g.getchannel('A').point(lambda v:min(255,int(v*ga)));g.putalpha(a);g.alpha_composite(im);g.save(f'{OUT}/{name}.png');return len(idx)
cx,cy=(E[0]+E[2])/2,(E[1]+E[3])/2
s=max(E[2]-E[0],E[3]-E[1])*1.12;full=(cx-s/2,cy-s/2,cx+s/2,cy+s/2)
draw('full',full,2000,2000,3.2,big=2)
G='Horror';hg=lambda i:G in cat[i]['genres']
draw('horror',full,2600,2600,4.6,big=1.5,lit=lambda i:1 if hg(i) else 0)
hoods=[]
for c in C:
    p=c['parts'][0];hoods.append((c['label'],c['genre'],'#%06x'%HEX.get(c['genre'],0x8e8e93),[(p[0]/65535-full[0])/s,(p[1]/65535-full[1])/s],p[3]))
json.dump(hoods,open(f'{OUT}/hoods.json','w'))
for g in('Western','Sports','War','Romance'):
    k=next((i for i,c in enumerate(C) if c['label']==g),None)
    if k is None: print('no',g);continue
    x,y,r,n=C[k]['parts'][0];x/=65535;y/=65535;r/=65535;r*=1.25
    draw('g-'+g,(x-r,y-r,x+r,y+r),700,700,7,keep=lambda i:P[i][2]==k,big=1.5,glow=24)
ids={t['id']:i for i,t in enumerate(cat)};st=ids['t-stranger-things-2016'];X,Y,_=P[st]
w=.075;box=(X-w*.36,Y-w*.30,X+w*.64,Y+w*1.05)
draw('zoom',box,1320,1782,8,big=1.2,glow=40,ga=.6)
