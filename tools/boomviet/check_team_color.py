import json, math, sys
from PIL import Image
RAW='E:/bomviet_export/raw'
TABLE=[(0,0,0),(45,5,0),(27,5,20),(128,0,-50),(-178,0,-30),(-155,0,0),(-77,0,0),(-40,0,0)]
def hue2rgb(p,q,t):
    if t<0: t+=1
    if t>1: t-=1
    if t<1/6: return p+(q-p)*6*t
    if t<1/2: return q
    if t<2/3: return p+(q-p)*(2/3-t)*6
    return p
def recolor(px,par):
    r,g,b,a=px
    if a==0: return px
    r,g,b=r/255,g/255,b/255
    mx,mn=max(r,g,b),min(r,g,b); l=(mx+mn)/2; d=mx-mn
    if d<=1e-6: h=s=0.0
    else:
        s=d/(2-mx-mn) if l>0.5 else d/(mx+mn)
        if mx==r: h=(g-b)/d+(6 if g<b else 0)
        elif mx==g: h=(b-r)/d+2
        else: h=(r-g)/d+4
        h/=6
    h=math.fmod(h+par[0]/360,1.0); s=min(s*(1+par[1]/100),1.0)
    if s<=0: c=[l,l,l]
    else:
        q=l*(1+s) if l<0.5 else l+s-l*s; p=2*l-q
        c=[hue2rgb(p,q,h+1/3),hue2rgb(p,q,h),hue2rgb(p,q,h-1/3)]
    dl=par[2]/100
    c=[x+(1-x)*dl if dl>=0 else x*(1+dl) for x in c]
    return tuple(int(round(min(max(x,0),1)*255)) for x in c)+(a,)
m=json.load(open(RAW+'/boom/sprites/manifest.json',encoding='utf-8'))
def layer(name):
    meta=m['Character/C01-WalkDown'+name]; f=meta['frames'][0]
    im=Image.open(RAW+f'/boom/sprites/Character/C01-WalkDown{name}.png').convert('RGBA').crop((f['l'],f['t'],f['r'],f['b']))
    return im,f['ax'],f['ay']
tot_bad=0
for t in range(8):
    shot=Image.open(f'exact_{t}.png').convert('RGBA')
    ref=Image.new('RGBA',shot.size,(0,0,0,0))
    adj,ax,ay=layer('LayerAdjust'); adj=adj.copy(); adj.putdata([recolor(p,TABLE[t]) for p in adj.getdata()])
    ref.alpha_composite(adj,(100-ax,100-ay))
    st,ax,ay=layer('LayerStatic'); ref.alpha_composite(st,(100-ax,100-ay))
    n=bad=0; maxd=0
    for p_ref,p_shot in zip(ref.getdata(),shot.getdata()):
        if p_ref[3]==255:
            n+=1; dd=max(abs(p_ref[i]-p_shot[i]) for i in range(3)); maxd=max(maxd,dd)
            if dd>2: bad+=1
    tot_bad+=bad
    print(f'mau {t}: {n} diem anh, lech>2: {bad}, lech lon nhat: {maxd}')
