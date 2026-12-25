"""Drum layers that come in under the music when the fighting is heavy: a field drum and a low drum, synthesized here.
Each layer has the tempo and exactly the length of its piece, so that both loops stay together.
Run from the project folder: python3 tools/make_drums.py [piece ...]. Needs numpy and ffmpeg."""
import os, re, subprocess, sys
import numpy as np

SR = 44100
# piece: beats per minute, bars of four beats, the bars where a phrase ends (a roll leads into the next one)
PIECES = {
    'day': (66, 48, 4),
    'night': (52, 32, 4),
    'shanghai_day': (72, 32, 4),
    'luodian_day': (60, 24, 4),
    'dachang_day': (64, 32, 4),
    'hangzhouwan_day': (46, 20, 4),
}


def noise(n, seed):
    return np.random.default_rng(seed).standard_normal(n)


def bandpass(x, lo, hi):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / np.sqrt(1 + (lo / np.maximum(f, 1)) ** 4) / np.sqrt(1 + (f / hi) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def low_drum(v, seed):
    """A big bass drum or timpani far back: a falling low tone and a soft thud of air."""
    d = 1.6; t = np.arange(int(SR * d)) / SR
    f = 62 + 30 * np.exp(-t / .05)
    tone = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / .45)
    air = bandpass(noise(len(t), seed), 40, 400) * np.exp(-t / .08) * .5
    return (tone + air) * np.clip(t / .004, 0, 1) * v


def snare(v, seed):
    """A field drum: the snap of the head and the rattle of the snares."""
    d = .5; t = np.arange(int(SR * d)) / SR
    head = np.sin(2 * np.pi * 185 * t) * np.exp(-t / .05) * .6
    rattle = bandpass(noise(len(t), seed), 1500, 7000) * np.exp(-t / .11)
    return (head + rattle) * np.clip(t / .002, 0, 1) * v


def put(x, y, at):
    n = len(x)
    for i in range(0, len(y), n):
        part = y[i:i + n]; a = (at + i) % n; k = min(len(part), n - a)
        x[a:a + k] += part[:k]; x[:len(part) - k] += part[k:]


def make(name, bpm, bars, phrase):
    beat = 60 / bpm
    n = round(bars * 4 * beat * SR)
    L, R = np.zeros(n), np.zeros(n)
    r = np.random.default_rng(len(name))
    hit = lambda y, sec, pan=.5: (put(L, y * (1 - pan) * 2, int(sec * SR)), put(R, y * pan * 2, int(sec * SR)))
    for b in range(bars):
        t0 = b * 4 * beat
        hit(low_drum(1.0, b), t0, .45)
        hit(low_drum(.55, b + 500), t0 + 2 * beat, .45)
        # the field drum: two strokes on the off-beats, a flam on four
        for k, v in ((1, .5), (3, .65)):
            hit(snare(v * r.uniform(.9, 1.05), b * 10 + k), t0 + k * beat, .6)
        hit(snare(.25, b * 10 + 7), t0 + 3 * beat - .03, .6)
        if b % phrase == phrase - 1:          # a roll swelling into the next phrase
            for j in range(16):
                hit(snare(.12 + .5 * j / 15, b * 100 + j), t0 + 2 * beat + j * beat / 8, .6)
    x = np.stack([L, R], 1).astype(np.float32)
    x /= np.abs(x).max() * 1.05
    x.tofile('/tmp/d.f32')
    src = ['-f', 'f32le', '-ar', str(SR), '-ac', '2', '-i', '/tmp/d.f32']
    rep = subprocess.run(['ffmpeg', '-hide_banner', *src, '-af', 'ebur128=peak=true', '-f', 'null', '-'], capture_output=True, text=True).stderr
    i = float(re.findall(r'I:\s+(-?[\d.]+) LUFS', rep)[-1]); pk = float(re.findall(r'Peak:\s+(-?[\d.]+) dBFS', rep)[-1])
    db = min(-24 - i, -2 - pk)
    out = f'assets/music/{name}_drums.ogg'
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', *src, '-af', f'volume={db}dB', '-c:a', 'libvorbis', '-q:a', '3', out], check=True)
    print(f'{out}: {n / SR:.3f} s ({n} samples), {i + db:.1f} LUFS')


if __name__ == '__main__':
    for k, v in PIECES.items():
        if len(sys.argv) < 2 or k in sys.argv[1:]:
            make(k, *v)
