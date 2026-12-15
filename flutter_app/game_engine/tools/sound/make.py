"""Creates every sound effect, ambience and music theme of the game from nothing but maths.
   No samples are used, so all of them are original work of this project.
   python make.py <out folder>      needs numpy and ffmpeg"""
import sys,os,subprocess,wave
import numpy as np
OUT=sys.argv[1]; os.makedirs(OUT,exist_ok=True); SR=44100; rng=np.random.default_rng(7); PAD=.2; LEN={}
def T(s): return np.arange(int(s*SR))/SR
def env(n,a=.005,d=.2,p=1): t=np.arange(n)/SR; return np.minimum(1,t/a)*np.exp(-t/d)**p
def band(x,lo,hi,soft=.25):
    F=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/SR); g=1/(1+np.exp(-(np.log(np.maximum(f,1))-np.log(lo))/soft*4))/(1+np.exp((np.log(np.maximum(f,1))-np.log(hi))/soft*4)); return np.fft.irfft(F*g,len(x))
def noise(s): return rng.standard_normal(int(s*SR))
def room(x,sec=1.2,wet=.25,lo=200,hi=5000):
    """simple reverb: decaying noise as the impulse response, different left and right"""
    x=np.atleast_2d(x); x=np.vstack([x,x]) if len(x)==1 else x; n=x.shape[1]; m=int(sec*SR); r=[]
    for c in x: h=band(rng.standard_normal(m),lo,hi)*np.exp(-np.arange(m)/SR/(sec/5)); h/=np.sqrt((h**2).sum()); N=n+m; w=np.fft.irfft(np.fft.rfft(c,N)*np.fft.rfft(h,N),N); d=np.zeros(N); d[:n]=c; r.append(d*(1-wet*.5)+w*wet)
    return np.array(r)
def wrap(x,n):
    """folds the tail back to the start so that a loop has no seam"""
    y=x[:,:n].copy(); t=x[:,n:]
    while t.shape[1]: k=min(n,t.shape[1]); y[:,:k]+=t[:,:k]; t=t[:,k:]
    return y
def save(name,x,peak=.8,kb=96,loop=False):
    x=np.atleast_2d(x).astype(float); x=x-x.mean(1,keepdims=True); x*=peak/np.abs(x).max()
    if loop: LEN[name]=round(x.shape[1]/SR,6); k=int(PAD*SR); x=np.hstack([x[:,-k:],x,x[:,:k]])
    w=f'{OUT}/{name}.wav'; f=wave.open(w,'wb'); f.setnchannels(len(x)); f.setsampwidth(2); f.setframerate(SR); f.writeframes((np.clip(x.T,-1,1)*32767).astype('<i2').tobytes()); f.close()
    subprocess.run(['ffmpeg','-y','-loglevel','error','-i',w,'-map_metadata','-1','-b:a',f'{kb}k',f'{OUT}/{name}.mp3'],check=True); os.remove(w); print(name,round(x.shape[1]/SR,1),'s',os.path.getsize(f'{OUT}/{name}.mp3')//1024,'KB')
def put(buf,x,t,g=1,pan=0):
    i=max(0,int(t*SR)); x=np.atleast_2d(x); n=min(x.shape[1],buf.shape[1]-i)
    if n>0: L,R=np.cos((pan+1)*np.pi/4),np.sin((pan+1)*np.pi/4); buf[0,i:i+n]+=x[0,:n]*g*L*1.2; buf[1,i:i+n]+=x[-1,:n]*g*R*1.2

# ---- instruments
def pluck(f,s=2.4,bright=.5,damp=.996):
    """string: a filtered noise burst that runs round a delay line"""
    n=int(s*SR); p=SR/f; N=int(p); fr=p-N-.5
    if fr<0: N-=1; fr+=1
    b=band(rng.uniform(-1,1,max(N*4,4096)),60,1200+6500*bright)[:N]; b/=np.abs(b).max()+1e-9; out=np.zeros(n); buf=np.zeros(n+N+2); buf[:N]=b
    k=N+1
    for st in range(N,n,N-1):      # block-wise: each block only needs the block before it
        e=min(st+N-1,n); i=np.arange(st,e); a=buf[i-N]; c=buf[np.maximum(i-N-1,0)]; buf[i]=damp*((1-fr)*a+fr*c)*.5+damp*.5*(c if fr<.5 else a)
    return buf[:n]*env(n,.002,s*.55)
def flute(f,s,vib=1.,breath=.05):
    t=T(s+.25); n=len(t); v=1+.006*vib*np.sin(2*np.pi*5.1*t)*np.clip((t-.25)*3,0,1); sl=1-.03*np.exp(-t/.045); ph=2*np.pi*np.cumsum(f*v*sl)/SR
    a=np.clip(t/.09,0,1)*np.clip((s+.2-t)/.2,0,1); y=np.sin(ph)+.28*np.sin(2*ph)+.1*np.sin(3*ph)+.03*np.sin(4*ph); return (y*(1+.08*np.sin(2*np.pi*5.1*t+1))+breath*band(noise(len(t)/SR)[:n] if len(t)<=int(len(t)/SR*SR) else np.pad(noise(len(t)/SR),(0,1))[:n],f*.9,f*6)*3)*a*.5
def pad(fs,s,warm=1400):
    t=T(s+1.6); y=np.zeros((2,len(t)))
    for f in fs:
        for d,p in((-.35,-.6),(.0,0),(.4,.6)):
            ff=f*2**(d*10/1200); z=sum(np.sin(2*np.pi*ff*k*t+rng.uniform(0,6))/k**1.5 for k in range(1,7)); y[0]+=z*(1-p)/2; y[1]+=z*(1+p)/2
    a=np.clip(t/1.3,0,1)**1.5*np.clip((s+1.5-t)/1.5,0,1)**1.5; return np.array([band(c,50,warm) for c in y])*a/len(fs)*.35
def bell_(f,s=2.2,h=(1,2.01,3.02,4.2),g=(1,.5,.22,.1)):
    t=T(s); return sum(a*np.sin(2*np.pi*f*k*t)*np.exp(-t*(1.6+k*1.1)/s*2) for k,a in zip(h,g))*np.minimum(1,t/.003)
def piano(f,s=2.6): t=T(s); return sum(np.sin(2*np.pi*f*k*np.sqrt(1+.0004*k*k)*t+k)*np.exp(-t*(1.1+.55*k))/k**1.25 for k in range(1,9))*np.minimum(1,t/.004)*.6
def dhin(s=.5,f=92): t=T(s); return np.sin(2*np.pi*(f*t+14*(1-np.exp(-t*26))/26*1))*np.exp(-t*7)+.25*np.sin(2*np.pi*f*2.8*t)*np.exp(-t*16)
def tin(s=.28,f=410): t=T(s); return (np.sin(2*np.pi*f*t)+.5*np.sin(2*np.pi*f*1.5*t))*np.exp(-t*22)*.7+band(noise(s),1500,6000)*np.exp(-t*130)*.5
def shaker(s=.09): return band(noise(s),4500,12000)*np.sin(np.pi*np.linspace(0,1,int(s*SR)))**2
def clap1(s=.16): t=T(s); return band(noise(s),rng.uniform(700,1100),rng.uniform(2200,3800))*np.exp(-t*rng.uniform(45,80))
def N(m): return 440*2**((m-69)/12)

# ---- effects
def effects():
    t=T(.12); save('tap',np.sin(2*np.pi*(880*t+900*t*t))*np.exp(-t*55),.5)
    b=np.zeros((2,int(.9*SR))); [put(b,bell_(N(m),.7),i*.07,.7) for i,m in enumerate((76,83))]; save('select',room(b,.8,.2),.6)
    b=np.zeros((2,int(1.3*SR))); [put(b,bell_(N(m),1.1),i*.1,.6) for i,m in enumerate((72,79))]; save('objective',room(b,1,.25),.6)
    b=np.zeros((2,int(1.6*SR))); [put(b,bell_(N(m),1.2),i*.085,.6,(-.3,.3)[i%2]) for i,m in enumerate((74,78,81,86))]; save('item',room(b,1.1,.28),.7)
    b=np.zeros((2,int(2*SR))); [put(b,bell_(N(m),1.5),i*.11,.6,(-.3,.3)[i%2]) for i,m in enumerate((67,71,74,79))]; put(b,pad([N(55),N(62),N(67)],.5),0,.5); save('success',room(b,1.3,.3),.75)
    b=np.zeros((2,int(5.2*SR)))
    for i,(m,s) in enumerate(((62,0),(66,.16),(69,.32),(74,.5),(73,.95),(74,1.15),(78,1.35),(81,1.7))): put(b,bell_(N(m),1.8),s,.5,.3*(-1)**i); put(b,pluck(N(m-12),2),s,.5)
    for c,s in(((50,57,62,66),0),((55,59,62,67),.9),((57,61,64,69),1.35),((50,57,62,66,74),1.75)): put(b,pad([N(m) for m in c],.9 if s<1.7 else 1.6,2400),s,1.1)
    for s in(0,.5,.95,1.35,1.7): put(b,dhin(.6,82),s,.9)
    put(b,band(noise(2),5000,14000)*np.exp(-T(2)*2.2),1.7,.12); save('fanfare',room(b,1.8,.3),.85)
    t=T(.22); save('slide',band(noise(.22),600,4200)*np.sin(np.pi*t/.22)**2,.35)
    b=np.zeros((2,int(1.6*SR))); [put(b,bell_(N(m),1,h=(1,2,3,4),g=(1,.3,.1,.05)),i*.2,.5) for i,m in enumerate((69,76,81))]; t=T(1.1); put(b,np.sin(2*np.pi*(120*t+60*t*t))*np.sin(np.pi*t/1.1),0,.15); save('boot',room(b,.9,.2),.55)
    b=np.zeros((2,int(1.3*SR)))
    for s in(0,.23,.46): t=T(.2); put(b,np.sin(2*np.pi*168*t)*np.exp(-t*38)+.6*np.sin(2*np.pi*331*t)*np.exp(-t*60)+.5*band(noise(.2),300,2600)*np.exp(-t*120),s,1-.1*s)
    save('knock',room(b,.5,.2,150,3000),.85)
    b=np.zeros((2,int(1.9*SR))); t=T(1.1); f=240+150*np.sin(2*np.pi*.8*t)+25*np.sin(2*np.pi*9*t); cr=np.sign(np.sin(2*np.pi*np.cumsum(f*.22)/SR)); put(b,band(cr*np.abs(band(noise(1.1),5,30)),350,2200)*np.sin(np.pi*t/1.1)**.7,.12,.5); t=T(.15); put(b,band(noise(.15),400,3500)*np.exp(-t*70)+np.sin(2*np.pi*140*t)*np.exp(-t*45),0,.5); put(b,np.sin(2*np.pi*95*T(.3))*np.exp(-T(.3)*22)+band(noise(.3),100,900)*np.exp(-T(.3)*40)*.6,1.22,.8); save('door',room(b,.6,.2),.7)
    b=np.zeros((2,int(.5*SR))); t=T(.05)
    for s,g in((0,.35),(.11,1)): put(b,band(noise(.05),1800,9000)*np.exp(-t*160)+.5*np.sin(2*np.pi*1150*t)*np.exp(-t*130)+.5*np.sin(2*np.pi*260*t)*np.exp(-t*90),s,g)
    save('usb',room(b,.3,.1),.7)
    t=T(.45); save('land',np.sin(2*np.pi*(62*t-30*t*t))*np.exp(-t*13)+band(noise(.45),150,1800)*np.exp(-t*12)*.5,.8)
    for k in range(4):
        t=T(.16); save(f'step_floor{k+1}',np.sin(2*np.pi*rng.uniform(95,120)*t)*np.exp(-t*55)*.7+band(noise(.16),500,3800)*(np.exp(-t*90)+.35*np.exp(-np.maximum(t-.05,0)*80)*(t>.05))*.6,.5)
        t=T(.2); save(f'step_dust{k+1}',band(noise(.2),300,2600)*np.sin(np.pi*np.minimum(1,t/.2)**.6)**2*(1+.6*band(noise(.2),20,90))+np.sin(2*np.pi*75*t)*np.exp(-t*45)*.4,.42)
    # the school bell: an iron plate struck with a hammer
    b=np.zeros((2,int(6.5*SR)))
    for i in range(7): s=2.4; t=T(s); f=742; put(b,sum(a*np.sin(2*np.pi*f*k*t+i)*np.exp(-t*d) for k,a,d in((1,1,1.5),(1.483,.7,2),(2.09,.55,2.6),(2.76,.4,3.6),(3.91,.28,5),(5.4,.18,8))),i*.46,.6*(1-.05*i))
    save('bell',room(b,1.6,.3),.6)
    b=np.zeros((2,int(7.5*SR)))
    for i in range(34):
        r=rng.uniform(.19,.27); p=rng.uniform(-.9,.9); g=rng.uniform(.35,1); s=rng.uniform(0,.5); e=rng.uniform(4.6,6.6)
        while s<e: put(b,clap1(),s+rng.normal(0,.012)+.02,g*min(1,(e-s)*1.2)*rng.uniform(.7,1),p); s+=r
    save('applause',room(b,.8,.3,200,7000),.75)

# ---- ambience (seamless loops)
def bird(kind):
    if kind==0: f=rng.uniform(2600,3600); return np.concatenate([np.sin(2*np.pi*np.cumsum(f+900*np.sin(np.pi*T(.09)/.09))/SR)*np.sin(np.pi*T(.09)/.09)**2 if i%2==0 else np.zeros(int(rng.uniform(.04,.09)*SR)) for i in range(rng.integers(5,11))])
    if kind==1: t=T(.5); return np.sin(2*np.pi*np.cumsum(np.where(t<.22,1250,1020)+np.zeros_like(t))/SR)*np.where(t<.22,np.sin(np.pi*t/.22),np.sin(np.pi*(t-.22)/.28))**1.5
    t=T(.32); f=2100+1400*t/.32+260*np.sin(2*np.pi*28*t); return np.sin(2*np.pi*np.cumsum(f)/SR)*np.sin(np.pi*t/.32)**2
def syll(f0,s,vow):
    t=T(s); ph=2*np.pi*np.cumsum(f0*(1+.05*np.sin(2*np.pi*2*t+rng.uniform(0,6))))/SR; src=sum(np.sin(k*ph)/k for k in range(1,24)); return sum(band(src,f*.82,f*1.2,.12)*g for f,g in vow)*np.sin(np.pi*t/s)**.8
VOW=[((750,1),(1200,.6),(2600,.2)),((420,1),(2000,.4),(2700,.2)),((480,1),(950,.6),(2500,.12)),((330,1),(2300,.35),(3000,.2))]
def murmur(sec,n,g=1):
    """far voices: random syllables, no words"""
    b=np.zeros((2,int((sec+2)*SR)))
    for i in range(n):
        s=rng.uniform(0,sec); f0=rng.uniform(190,320); p=rng.uniform(-.9,.9); a=rng.uniform(.2,1)
        for k in range(rng.integers(3,9)): l=rng.uniform(.09,.2); put(b,syll(f0*rng.uniform(.9,1.15),l,VOW[rng.integers(4)]),s,a*g,p); s+=l*rng.uniform(.85,1.25)
    return b
def ambience():
    s=24; n=s*SR; air=np.array([band(rng.standard_normal(n),80,700)*(1+.3*np.sin(2*np.pi*np.arange(n)/n*2+k)) for k in(0,2)])*.35; lv=np.array([band(rng.standard_normal(n),1800,6500)*np.maximum(0,np.sin(2*np.pi*np.arange(n)/n*3+k))**2 for k in(0,1)])*.08; b=np.zeros((2,n+6*SR))
    for i in range(20): put(b,bird(rng.integers(3)),rng.uniform(0,s),rng.uniform(.04,.2),rng.uniform(-1,1))
    b=room(b,1.6,.45,600,7000); m=room(murmur(s,16,.1),1.8,.8,250,2200); save('a_school',(air+lv)+wrap(b,n)+wrap(m,n)*1.3,.55,72,True)
    m=room(murmur(16,26,.16),.9,.6,200,2600); n=16*SR; save('a_class',wrap(m,n)+np.array([band(rng.standard_normal(n),60,500) for _ in(0,1)])*.06,.45,64,True)
    n=10*SR; a=np.arange(n)/n*2*np.pi; save('a_wind',np.array([band(rng.standard_normal(n),140,520)*(1+.45*np.sin(a*3+k))+.5*band(rng.standard_normal(n),500,1600)*(1+.6*np.sin(a*4+k+1)) for k in(0,1.2)]),.6,64,True)

# ---- music: Mohanam and friends on plucked strings, bamboo flute, warm strings and light hand drums
def song(name,bpm,bars,chords,mel,style,key=62,kb=96):
    q=60/bpm; L=bars*4*q; n=int(L*SR); b=np.zeros((2,n+7*SR)); dry=np.zeros((2,n+7*SR))
    for i in range(bars):
        c=chords[i%len(chords)]; t0=i*4*q; put(b,pad([N(key+m-12) for m in c]+[N(key+c[0]-24)],4*q,style.get('warm',1300)),t0,style['pad'])
        if style.get('bass'): [put(dry,pluck(N(key+c[0]-24),2,.15,.998),t0+o*q,style['bass']*g) for o,g in((0,1),(2.5,.6))]
        pat=style['arp']; notes=[c[k%len(c)]+12*(k//len(c)) for k in range(8)]
        for j,k in enumerate(pat):
            if k is not None: f=N(key+notes[k]); x=pluck(f,2.2,.45) if style['ins']=='string' else piano(f); put(dry,x,t0+j*4*q/len(pat)+rng.normal(0,.004),style['arpg']*(1 if j%4==0 else .72),.35*np.sin(j*1.3))
        if style.get('drum') and i>=style.get('from',0):
            for j,h in enumerate(style['drum']):
                tt=t0+j*q/2; g=style['dg']
                if h=='D': put(dry,dhin(),tt,g)
                elif h=='t': put(dry,tin(),tt,g*.35,.25)
                elif h=='d': put(dry,dhin(.4,120),tt,g*.55)
                if style.get('shake'): put(dry,shaker(),tt,g*.12,-.3)
    for st,ln,m,*v in mel:
        x=flute(N(key+m),ln*q*.96) if style.get('lead','flute')=='flute' else (pluck(N(key+m),2.4,.6) if style['lead']=='string' else piano(N(key+m),3)); put(b,x,st*q,style['leadg'],.08)
    x=room(b,2.6,.42,180,5200)+np.pad(room(dry,1.6,.22,200,6000),((0,0),(0,int(1.0*SR)+int(0)) ))[:, :b.shape[1]+int(2.6*SR)]; save(name,wrap(x,n),.72,kb,True)
def line(*a):
    """(beats, note) pairs one after another; None is a rest"""
    t=0; r=[]
    for b,m in a:
        if m is not None: r.append((t,b,m))
        t+=b
    return r
def music():
    I,V,vi,IV,ii=(0,4,7,12),(-5,2,7,11),(-3,4,9,12),(-7,0,5,9),(2,5,9,14)
    hope=line((2,None),(1,4),(1,7),(3,9),(1,7),(2,4),(1,2),(1,0),(4,2),(2,None),(1,4),(1,7),(3,12),(1,9),(2,7),(1,4),(1,2),(4,4),(2,9),(1,12),(1,14),(3,16),(1,14),(2,12),(2,9),(3,7),(1,4),(2,2),(1,4),(1,7),(2,4),(2,2),(4,0),(4,None))
    song('m_hope',84,16,[I,vi,IV,V],hope,dict(pad=1.1,bass=.5,ins='string',arp=[0,2,1,3,2,1,3,2],arpg=.32,drum='D.tdD.t.',dg=.32,**{'from':4},leadg=.34,shake=1))
    walk=line((1,0),(1,2),(1,4),(1,7),(2,9),(2,7),(1,9),(1,12),(1,9),(1,7),(4,4),(1,2),(1,4),(1,7),(1,4),(2,2),(2,0),(4,2),(4,None),(1,7),(1,9),(1,12),(1,14),(2,16),(2,14),(1,12),(1,14),(1,12),(1,9),(4,7),(1,9),(1,7),(1,4),(1,2),(2,4),(2,2),(4,0),(4,None))
    song('m_walk',104,16,[I,I,IV,V,vi,IV,ii,V],walk,dict(pad=.7,bass=.6,ins='string',arp=[0,3,2,3,1,3,2,3],arpg=.34,drum='D.tdDdt.',dg=.42,leadg=.24,lead='string',shake=1))
    song('m_class',72,12,[I,IV,vi,V],line((4,None),(2,7),(2,9),(6,4),(2,None),(2,2),(2,4),(6,0),(2,None),(2,9),(2,12),(5,7),(3,None),(4,4),(6,2)),dict(pad=1.2,ins='piano',arp=[0,None,2,None,3,None,1,None],arpg=.2,leadg=.2,lead='piano',warm=1000),kb=80)
    m=(0,3,7,12); VI=(-4,3,8,12); III=(3,7,10,15); VII=(-2,5,10,14)
    heart=line((4,None),(2,7),(1,8),(1,7),(4,3),(1,2),(1,3),(2,5),(4,7),(2,12),(1,10),(1,8),(4,7),(1,5),(1,7),(2,3),(6,2),(2,None),(2,7),(2,12),(3,14),(1,15),(2,14),(2,12),(3,10),(1,12),(4,7),(2,8),(2,7),(2,5),(2,3),(8,5))
    song('m_heart',66,16,[m,VI,III,VII],heart,dict(pad=1.4,bass=.35,ins='piano',arp=[0,1,2,3,2,1,2,1],arpg=.22,leadg=.4,warm=1100),key=60)
    win=line((1,7),(1,9),(2,12),(1,14),(1,12),(2,16),(1,14),(1,12),(1,9),(1,12),(4,7),(1,7),(1,9),(2,12),(1,14),(1,16),(2,19),(1,16),(1,14),(2,12),(4,14),(1,16),(1,14),(1,12),(1,9),(2,12),(2,7),(1,9),(1,12),(2,14),(4,16),(1,12),(1,9),(1,7),(1,4),(2,9),(2,7),(1,12),(1,14),(2,16),(4,12))
    song('m_win',108,16,[I,IV,vi,V],win,dict(pad=1.2,bass=.6,ins='string',arp=[0,2,3,2,1,2,3,2],arpg=.34,drum='DdtdD.td',dg=.5,leadg=.34,warm=2000,shake=1))
w=sys.argv[2:] or ['effects','ambience','music']
for k in w: globals()[k]()
if LEN:
    import json; p=f'{OUT}/loops.json'; old=json.load(open(p)) if os.path.exists(p) else {}; json.dump({**old,**LEN},open(p,'w'))
