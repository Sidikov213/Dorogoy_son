# Синтез звуковых эффектов для промо (детерминированно, seed фиксирован).
import numpy as np, wave
SR=44100; rng=np.random.default_rng(7)
def save(name, x, peak=0.8):
    x=x/ (np.max(np.abs(x))+1e-9) * peak
    pcm=(x*32767).astype(np.int16)
    with wave.open(f'public/audio/sfx/{name}.wav','wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes())
def t(d): return np.arange(int(SR*d))/SR
def env(n, a=0.005, d=0.3):
    tt=np.arange(n)/SR; return (1-np.exp(-tt/a))*np.exp(-tt/d)
def bandnoise(n, lo, hi):
    X=np.fft.rfft(rng.standard_normal(n)); f=np.fft.rfftfreq(n,1/SR); X[(f<lo)|(f>hi)]=0; return np.fft.irfft(X,n)
# лампа «推闸»: низкий удар + щелчок
x=t(0.6); clunk=np.sin(2*np.pi*62*x)*env(len(x),0.002,0.12)+0.5*bandnoise(len(x),800,5000)*env(len(x),0.0005,0.012)
save('lamp-clunk', clunk, 0.7)
# whoosh: шум со сдвигом полосы
n=int(SR*0.9); x=bandnoise(n,200,6000); tt=np.arange(n)/SR
sweep=np.sin(np.pi*np.clip(tt/0.9,0,1))**2
lp=np.convolve(x, np.ones(18)/18, 'same')
save('whoosh', (0.6*lp+0.4*x)*sweep, 0.55)
# sparkle: высокие короткие тоны
x=t(0.9); sp=np.zeros_like(x)
for i,f in enumerate([2637,3136,3951,4699,3520]):
    s=int(i*0.07*SR); seg=np.sin(2*np.pi*f*x[:len(x)-s])*env(len(x)-s,0.002,0.18); sp[s:]+=seg*(0.9-0.12*i)
save('sparkle', sp, 0.35)
# snap: короткий мягкий щелчок
x=t(0.25); snap=bandnoise(len(x),1500,9000)*env(len(x),0.0003,0.02)+0.6*np.sin(2*np.pi*180*x)*env(len(x),0.001,0.04)
save('snap', snap, 0.5)
# печать чека: матричный принтер ~18 импульсов/с
d=1.5; x=t(d); pr=np.zeros_like(x)
for k in range(int(d*22)):
    s=int(k*SR/22); m=min(len(x)-s, int(0.03*SR))
    burst=bandnoise(m,1800,5200)*env(m,0.001,0.008)
    pr[s:s+m]+=burst*(0.8+0.2*np.sin(k))
pr*=np.clip(np.minimum(x/0.05,(d-x)/0.1),0,1)
save('printer', pr, 0.45)
# гул сканера
d=4.0; x=t(d); hum=(np.sin(2*np.pi*120*x)+0.4*np.sin(2*np.pi*240*x)+0.15*bandnoise(len(x),2000,4000))
hum*=np.clip(np.minimum(x/0.4,(d-x)/0.5),0,1)
save('scan-hum', hum, 0.25)
# шаги: мягкие тапы
x=t(0.12); tap=np.sin(2*np.pi*95*x)*env(len(x),0.001,0.03)+0.3*bandnoise(len(x),300,1500)*env(len(x),0.001,0.02)
save('step', tap, 0.5)
# удар: суб + шум
x=t(1.4); imp=np.sin(2*np.pi*48*x*(1-0.3*x))*env(len(x),0.002,0.35)+0.5*bandnoise(len(x),100,3000)*env(len(x),0.001,0.08)
save('impact', imp, 0.75)
print('ok')
