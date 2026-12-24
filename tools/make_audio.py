import numpy as np, wave
from scipy.signal import butter, sosfilt
SR=44100; rng=np.random.default_rng(11)
def N(t): return rng.standard_normal(int(SR*t))
def F(x,lo=None,hi=None):
    if lo: x=sosfilt(butter(2,lo,'hp',fs=SR,output='sos'),x)
    if hi: x=sosfilt(butter(2,hi,'lp',fs=SR,output='sos'),x)
    return x
def E(n,tau,att=.0008): t=np.arange(n)/SR; return np.exp(-t/tau)*np.clip(t/att,0,1)
def thump(d,f0,f1,tau): t=np.arange(int(SR*d))/SR; f=f1+(f0-f1)*np.exp(-t/.05); return np.sin(2*np.pi*np.cumsum(f)/SR)*np.exp(-t/tau)
def echo(x,taps):
    o=np.concatenate([x,np.zeros(int(SR*max(a for a,_ in taps)))])
    for a,g in taps: k=int(a*SR); o[k:k+len(x)]+=F(x,hi=1800)*g
    return o
def save(name,x,peak=.9):
    x=np.tanh(x/np.abs(x).max()*1.7); x=x/np.abs(x).max()*peak; k=min(800,len(x)); x[-k:]*=np.linspace(1,0,k)
    w=wave.open(f'assets/audio/{name}.wav','wb'); w.setparams((1,2,SR,0,'NONE','')); w.writeframes((x*32767).astype('<i2').tobytes()); w.close()
def rifle(b=0): x=N(.45); return echo(F(x,900,9000)*E(len(x),.016)*1.4+F(x,150,1400+b)*E(len(x),.06),[(.09,.22),(.19,.13)])
save('rifle1',rifle()); save('rifle2',rifle(500))
x=N(.16); save('mg',F(x,500,6000)*E(len(x),.02)+F(x,120,900)*E(len(x),.035),.75)
def boom(d,lo,tau,f0,f1,crack): x=N(d); y=F(x,25,lo)*E(len(x),tau)*1.9+thump(d,f0,f1,tau*.8)*1.1+F(x,1500,8000)*E(len(x),.02)*crack; return y
save('tank',echo(boom(1.0,1500,.16,130,48,.8),[(.13,.3),(.29,.16)]))
save('howitzer',echo(boom(1.8,700,.38,90,30,.6),[(.21,.35),(.5,.2)]))
save('naval',echo(boom(2.6,480,.62,70,22,.35),[(.3,.45),(.72,.28),(1.2,.15)]),.95)
save('explosion',echo(boom(2.0,900,.42,80,26,.9)+np.concatenate([np.zeros(int(.12*SR)),F(N(1.88),700,3500)*E(int(1.88*SR),.35)*.25*(rng.random(int(1.88*SR))>.6)]),[(.24,.3)]))
x=N(1.5); save('splash',F(x,300,3800)*E(len(x),.4,.06)+thump(1.5,90,35,.12)*.7,.75)
t=np.arange(int(SR*1.1))/SR; f=1500-900*t/1.1; save('whistle',(np.sin(2*np.pi*np.cumsum(f)/SR)*.5+F(N(1.1),900,3000)[:len(t)]*.45)*(t/1.1)**1.6,.42)
x=N(.12); save('ping',np.sin(2*np.pi*2300*np.arange(len(x))/SR)*E(len(x),.025)+F(x,2500)*E(len(x),.012),.5)
t=np.arange(SR*2)/SR; save('engine',(np.sign(np.sin(2*np.pi*27*t))*.3+F(N(2),40,420)*1.0)*(.7+.3*np.sin(2*np.pi*13.5*t)),.35)
