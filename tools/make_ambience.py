"""Background sounds of the battlefield, made from noise and sine waves: wind, insects at night, running water, distant guns.
Run from the project folder: python3 tools/make_ambience.py [name ...]. Needs numpy and ffmpeg.
Each sound is a loop. Everything is shaped in the frequency domain over the whole loop, and every event that runs past
the end wraps round to the start, so the loop has no seam."""
import os, subprocess, sys
import numpy as np

SR = 44100
OUT = 'assets/ambience/'


def band(n, lo, hi, tilt=0.0, seed=0):
    """Noise of n samples with only the frequencies lo..hi (Hz), louder low down by `tilt` dB per octave; periodic."""
    r = np.random.default_rng(seed)
    f = np.fft.rfftfreq(n, 1 / SR)
    spec = r.standard_normal(len(f)) + 1j * r.standard_normal(len(f))
    g = ((f >= lo) & (f <= hi)).astype(float)
    edge = 0.25           # soft edges, a quarter octave
    g = np.clip(np.minimum(np.log2(np.maximum(f, 1) / lo) / edge + 1, np.log2(hi / np.maximum(f, 1)) / edge + 1), 0, 1)
    g *= (np.maximum(f, lo) / lo) ** (tilt / 6.02)
    x = np.fft.irfft(spec * g, n)
    return x / np.abs(x).std()


def slow(n, period, seed, depth=1.0):
    """A slowly changing level 0..1 that repeats over the loop: gusts, swells."""
    r = np.random.default_rng(seed)
    t = np.arange(n) / n
    v = np.zeros(n)
    k = max(1, int(n / SR / period))
    for i in range(1, 4):
        v += r.uniform(.4, 1) / i * np.sin(2 * np.pi * (k * i) * t + r.uniform(0, 6.3))
    v = (v - v.min()) / (v.max() - v.min())
    return 1 - depth + depth * v


def put(x, y, at):
    """Adds y into the loop x at sample `at`, wrapping round the end."""
    n = len(x)
    for i in range(0, len(y), n):
        part = y[i:i + n]
        a = (at + i) % n
        k = min(len(part), n - a)
        x[a:a + k] += part[:k]
        x[:len(part) - k] += part[k:]


def lowpass(y, hz):
    f = np.fft.rfftfreq(len(y), 1 / SR)
    return np.fft.irfft(np.fft.rfft(y) / np.sqrt(1 + (f / hz) ** 4), len(y))


def save(name, left, right, lufs):
    os.makedirs(OUT, exist_ok=True)
    x = np.stack([left, right], 1).astype(np.float32)
    x /= np.abs(x).max() * 1.05
    x.tofile('/tmp/a.f32')
    src = ['-f', 'f32le', '-ar', str(SR), '-ac', '2', '-i', '/tmp/a.f32']
    rep = subprocess.run(['ffmpeg', '-hide_banner', *src, '-af', 'ebur128=peak=true', '-f', 'null', '-'], capture_output=True, text=True).stderr
    import re
    i = float(re.findall(r'I:\s+(-?[\d.]+) LUFS', rep)[-1]); pk = float(re.findall(r'Peak:\s+(-?[\d.]+) dBFS', rep)[-1])
    db = min(lufs - i, -3 - pk)
    out = OUT + name + '.ogg'
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', *src, '-af', f'volume={db}dB', '-c:a', 'libvorbis', '-q:a', '3', out], check=True)
    print(f'{out}: {len(left) / SR:.0f} s, {i + db:.1f} LUFS, {os.path.getsize(out) // 1024} KB')


def wind():
    """Wind over open fields: a low rush that rises and falls in gusts, a thin whistle on the strongest."""
    n = SR * 48
    out = []
    for side in (0, 1):
        body = band(n, 60, 900, -4, seed=10 + side)
        g = slow(n, 9, 20, .75) * (0.85 + 0.15 * slow(n, 3, 30 + side))
        hiss = band(n, 900, 3500, -3, seed=40 + side) * .25 * slow(n, 9, 20, 1.0) ** 3
        out.append(body * g + hiss)
    save('wind', *out, -30)


def insects():
    """A summer and autumn night in the fields: several crickets, each chirping on its own pitch and beat, and a faint hum."""
    n = SR * 40
    L, R = np.zeros(n), np.zeros(n)
    r = np.random.default_rng(5)
    for k in range(7):
        pitch = r.uniform(3900, 5200); every = r.uniform(.42, .9); pan = r.uniform(.1, .9); far = r.uniform(.25, 1.0)
        pulses = int(r.integers(2, 5)); gap = r.uniform(.022, .035)
        t = np.arange(int(SR * .02)) / SR
        pulse = np.sin(2 * np.pi * pitch * t) * np.sin(np.pi * t / t[-1]) ** 2
        chirp = np.zeros(int(SR * (gap * pulses + .03)))
        for j in range(pulses):
            a = int(j * gap * SR); chirp[a:a + len(pulse)] += pulse
        at = r.uniform(0, every)
        rest = 0.0
        while at < n / SR:
            if r.random() < .08:                 # now and then a cricket pauses
                rest = r.uniform(1.5, 5)
            if rest <= 0:
                put(L, chirp * far * (1 - pan) * r.uniform(.8, 1), int(at * SR))
                put(R, chirp * far * pan * r.uniform(.8, 1), int(at * SR))
            rest -= every
            at += every * r.uniform(.97, 1.03)
    hum = band(n, 5500, 8000, 0, 77) * .01
    L += hum + band(n, 80, 400, -6, 78) * .05        # a breath of air under it
    R += band(n, 5500, 8000, 0, 79) * .01 + band(n, 80, 400, -6, 80) * .05
    save('insects', L, R, -33)


def water():
    """A creek or river bank: a soft rush with small lapping and bubbling sounds."""
    n = SR * 36
    out = []
    r = np.random.default_rng(9)
    for side in (0, 1):
        x = band(n, 150, 2500, -3, 90 + side) * .35 * slow(n, 4, 91 + side, .4)
        for i in range(int(n / SR * 9)):          # little bubbles: short rising tones
            d = r.uniform(.015, .05); t = np.arange(int(SR * d)) / SR
            f0 = r.uniform(350, 1400)
            f = f0 * (1 + 1.8 * t / d)
            y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / (d * .35)) * r.uniform(.1, .45)
            put(x, y, int(r.uniform(0, n)))
        for i in range(int(n / SR * 1.2)):        # lapping against the bank
            d = r.uniform(.25, .6)
            y = band(int(SR * d), 200, 1200, -3, int(r.integers(1e6))) * np.hanning(int(SR * d)) * r.uniform(.3, .7)
            put(x, y, int(r.uniform(0, n)))
        out.append(x)
    save('water', *out, -31)


def guns():
    """Guns far away: dull thuds with a long rolling tail, single and in short series, never close."""
    n = SR * 60
    L, R = np.zeros(n), np.zeros(n)
    r = np.random.default_rng(13)
    at = 1.0
    while at < 60:
        shots = 1 if r.random() < .6 else int(r.integers(2, 5))
        pan = r.uniform(.15, .85); far = r.uniform(.35, 1.0)
        for s in range(shots):
            d = 3.5
            t = np.arange(int(SR * d)) / SR
            body = band(len(t), 25, 180, -6, int(r.integers(1e6))) * np.exp(-t / r.uniform(.5, 1.1)) * np.clip(t / .02, 0, 1)
            thud = np.sin(2 * np.pi * np.cumsum(55 * np.exp(-t / .3) + 32) / SR) * np.exp(-t / .25)
            roll = band(len(t), 40, 300, -4, int(r.integers(1e6))) * np.exp(-((t - 1.0) / .9) ** 2) * .4
            y = lowpass(body + thud * .8 + roll, 220) * far
            k = int((at + s * r.uniform(.6, 1.6)) * SR)
            put(L, y * (1 - pan), k); put(R, y * pan, k)
        at += r.uniform(2.5, 9)
    L += band(n, 20, 120, -6, 14) * .03; R += band(n, 20, 120, -6, 15) * .03    # the low rumble of a front that never sleeps
    save('guns', L, R, -32)


if __name__ == '__main__':
    want = sys.argv[1:]
    for f in (wind, insects, water, guns):
        if not want or f.__name__ in want:
            f()
