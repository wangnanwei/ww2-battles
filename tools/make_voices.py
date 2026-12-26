"""Soldiers' voices, bugle calls and the noise of a retreat, for the battles. Nothing is recorded: the voices are made
here by formant synthesis (a glottal pulse train shaped by the resonances of the mouth), the bugles are played on the
trumpet of FluidR3 GM (Frank Wen, MIT licence) as natural notes, the steps and shots are shaped noise.

Run from the project folder: python3 tools/make_voices.py [name ...]. Needs numpy, mido, fluidsynth, ffmpeg and
/usr/share/sounds/sf2/FluidR3_GM.sf2. Writes assets/voices/*.ogg (stereo).

How it sounds: one synthesized voice on its own is plainly a machine. A crowd of fifteen to twenty-five of them, each with
its own pitch, timing, mouth size and roughness, blurred by the echo of the houses and heard from a distance, reads as men
shouting. The words are carried by their vowels, their hiss and their rhythm ("chooong-aaa", "shaa!", "ban-zaaai"), so
they are heard best as the cry of a crowd; a single clear word is beyond this method. The calls are original tunes on
the natural notes of a bugle, not the historical calls of either army.
"""
import os, subprocess, sys
import numpy as np
import mido

SR = 44100
OUT = 'assets/voices/'
SF = '/usr/share/sounds/sf2/FluidR3_GM.sf2'
N, HOP = 1024, 256
FREQS = np.fft.rfftfreq(N, 1 / SR)
WIN = np.hanning(N + 1)[:N]
TILT = np.clip(FREQS / 600, 1, 11) ** 1.05    # a shout is pressed: its upper harmonics are much stronger than in speech

# Shouted vowels: formant frequencies and bandwidths (Hz). Shouting raises the first formant and widens the mouth.
V = {
    'a': ([850, 1300, 2600, 3500, 4300], [110, 120, 160, 250, 300]),
    'o': ([560, 900, 2500, 3400, 4200], [90, 100, 150, 250, 300]),
    'u': ([400, 850, 2300, 3300, 4200], [80, 100, 150, 250, 300]),
    'e': ([600, 1800, 2600, 3500, 4300], [90, 120, 160, 250, 300]),
    'i': ([360, 2200, 2950, 3700, 4400], [70, 120, 170, 250, 300]),
    'ii': ([320, 1500, 2400, 3400, 4300], [70, 110, 160, 250, 300]),   # Mandarin zhi/shi, the retroflex buzz
    'ng': ([280, 1100, 2300, 3300, 4200], [120, 250, 300, 400, 400]),
    'n': ([260, 1500, 2500, 3400, 4200], [120, 250, 300, 400, 400]),
    'ai': ([800, 1450, 2550, 3500, 4300], [110, 120, 160, 250, 300]),
}
# Noise: centre and width (Hz) of the hiss of each consonant.
HISS = {'sh': (3000, 2600), 's': (6000, 4000), 'h': (1500, 2500), 'ts': (5500, 4000), 'burst_k': (1800, 1500),
        'burst_t': (4200, 4000), 'burst_d': (3500, 3000), 'burst_b': (900, 1200), 'burst_g': (1800, 1500), 'z': (5500, 3500)}

rng = np.random.default_rng(813)


def envelope(F, B, scale=1.0):
    """Magnitude response of a cascade of two-pole resonators, 1 at 0 Hz: the shape of the mouth on the frequency axis."""
    h = np.ones_like(FREQS)
    for f, b in zip(F, B):
        f = f * scale
        h *= (f * f + (b / 2) ** 2) / np.sqrt(((FREQS - f) ** 2 + (b / 2) ** 2) * ((FREQS + f) ** 2 + (b / 2) ** 2))
    top = F[2] * scale       # the higher poles, left out of the cascade: without them the top falls off a cliff
    return h * np.maximum(FREQS / top, 1) ** 3.5


def hiss_env(c, w):
    return np.exp(-0.5 * ((FREQS - c) / (w / 2)) ** 2)


def smooth_noise(n, rate, seed=None):
    """Slow random wobble, unit size, changing about `rate` times a second."""
    r = np.random.default_rng(seed if seed is not None else rng.integers(1 << 30))
    k = max(4, int(n / SR * rate) + 4)
    pts = r.standard_normal(k)
    return np.interp(np.arange(n), np.linspace(0, n, k), pts)


def glottis(f0, open_q=0.45, rough=0.15, breath=0.25):
    """Glottal flow derivative for a pitch track f0 (Hz per sample): Rosenberg pulses with jitter, shimmer,
    alternate pulses unequal (the strain of a shout) and breath noise at each opening."""
    n = len(f0)
    ph = np.cumsum(f0 / SR)
    k = np.floor(ph).astype(int)
    p = ph - k
    tp, tn = open_q * 0.66, open_q * 0.34
    g = np.where(p < tp, 0.5 * (1 - np.cos(np.pi * p / tp)), np.where(p < tp + tn, np.cos(0.5 * np.pi * (p - tp) / tn), 0.0))
    shimmer = 1 + 0.12 * rng.standard_normal(k.max() + 2)
    shimmer *= 1 + rough * np.where(np.arange(k.max() + 2) % 2 == 0, 1, -1)
    g = g * shimmer[k]
    d = np.diff(g, prepend=0.0) * SR / np.maximum(f0, 50)
    noise = rng.standard_normal(n) * (0.3 + 0.7 * g)          # louder while the glottis is open
    return d + breath * noise * 2.0


def utter(parts, f0_curve, scale=1.0, open_q=0.45, rough=0.15, breath=0.25, jitter=0.03):
    """One voice saying a sequence of parts. A part is (kind, seconds, what): kind 'v' a voiced sound (what: vowel key,
    or two keys 'o>a' gliding), 'f' a hiss (what: HISS key), 'b' a stop (what: burst key; silence then a click),
    'gap' silence. f0_curve(t 0..1) gives the pitch along the whole word. Returns the mono samples."""
    total = sum(p[1] for p in parts)
    n = int(total * SR) + N
    t = np.arange(n) / SR
    f0 = np.array([f0_curve(min(x / total, 1.0)) for x in t[::64]])
    f0 = np.interp(np.arange(n), np.arange(0, n, 64)[:len(f0)], f0)
    f0 *= 1 + jitter * smooth_noise(n, 7) + 0.012 * smooth_noise(n, 60)
    src = glottis(f0, open_q, rough, breath)
    hiss = rng.standard_normal(n)
    # targets for every frame: formants, voice level, hiss level and shape
    frames = (n - N) // HOP + 1
    out = np.zeros(n)
    norm = np.zeros(n)
    marks = []          # (start time, end time, part)
    at = 0.0
    for p in parts:
        marks.append((at, at + p[1], p))
        at += p[1]

    def state(time):
        for i, (a, b, p) in enumerate(marks):
            if time < b or i == len(marks) - 1:
                return i, (time - a) / max(b - a, 1e-6), p
        return len(marks) - 1, 1.0, marks[-1][2]

    def vowel(key, x):
        if '>' in key:
            a, b = key.split('>')
            w = np.clip((x - 0.25) / 0.5, 0, 1)
            fa, ba = V[a]
            fb, bb = V[b]
            return [fa[i] * (1 - w) + fb[i] * w for i in range(5)], [ba[i] * (1 - w) + bb[i] * w for i in range(5)]
        return V[key]

    last_v = V['a']
    for fr in range(frames):
        s = fr * HOP
        time = (s + N / 2) / SR
        i, x, p = state(time)
        kind, dur, what = p
        vol, noise_lvl, nshape = 0.0, 0.0, None
        if kind == 'v':
            F, B = vowel(what, x)
            last_v = (F, B)
            vol = 1.0 if what not in ('ng', 'n') else 0.35
            # soft edges at the start and end of the word
            if i == 0:
                vol *= min(1.0, x * dur / 0.04)
            if i == len(marks) - 1:
                vol *= min(1.0, (1 - x) * dur / 0.12 + 0.02)
        elif kind == 'f':
            F, B = last_v
            c, w = HISS[what]
            nshape = hiss_env(c, w)
            noise_lvl = 0.55 * np.sin(np.pi * min(max(x, 0), 1)) ** 0.5
            if what == 'z':         # voiced hiss
                vol = 0.3
        elif kind == 'b':
            F, B = last_v
            if x > 0.7:
                c, w = HISS[what]
                nshape = hiss_env(c, w)
                noise_lvl = 1.0 * (1 - (x - 0.7) / 0.3)
            if what in ('burst_b', 'burst_d', 'burst_g') and x < 0.7:
                vol = 0.08             # voice bar under the closure
        else:
            F, B = last_v
        seg = np.zeros(N)
        if vol > 0:
            spec = np.fft.rfft(src[s:s + N] * WIN) * envelope(F, B, scale) * TILT
            seg += np.fft.irfft(spec, N) * vol
        if noise_lvl > 0:
            spec = np.fft.rfft(hiss[s:s + N] * WIN) * nshape
            seg += np.fft.irfft(spec, N) * noise_lvl * 12.0
        out[s:s + N] += seg * WIN
        norm[s:s + N] += WIN * WIN
    out /= np.maximum(norm, 1e-3)
    out[norm < 0.05] = 0.0
    hp = np.fft.rfftfreq(n, 1 / SR)
    out = np.fft.irfft(np.fft.rfft(out) / np.sqrt(1 + (90 / np.maximum(hp, 1)) ** 4), n)    # no rumble below the voice
    return out[:int(total * SR)]


# ---- the words. f0 curves give pitch over the word (0..1), as a ratio to the speaker's shouting pitch.

def flat_fall(t):           # high and level, falling at the end: Mandarin first tone, shouted
    return 1.0 + 0.06 * min(t / 0.15, 1) - 0.25 * max(0.0, (t - 0.75) / 0.25) ** 2


def rise_fall(t):
    return 0.88 + 0.22 * np.sin(np.pi * min(t / 0.8, 1.0) * 0.7) - 0.25 * max(0.0, (t - 0.8) / 0.2)


def dip_fall(t):            # 顶住: low first syllable, the second falls from high
    return 0.82 + 0.1 * t if t < 0.45 else 1.12 - 0.35 * (t - 0.45) / 0.55


def sharp_fall(t):          # 打! 杀! one syllable thrown out
    return 1.05 - 0.3 * t ** 1.5


WORDS = {
    # Chinese
    'chong_a': ([('gap', 0.03, ''), ('f', 0.09, 'sh'), ('v', 0.18, 'o'), ('v', 0.12, 'ng'), ('v', 0.75, 'a')], flat_fall),
    'sha': ([('f', 0.12, 'sh'), ('v', 0.55, 'a')], sharp_fall),
    'sha_long': ([('f', 0.13, 'sh'), ('v', 0.95, 'a')], flat_fall),
    'ding_zhu': ([('b', 0.06, 'burst_d'), ('v', 0.12, 'i'), ('v', 0.1, 'ng'), ('f', 0.08, 'sh'), ('v', 0.32, 'u')], dip_fall),
    'da': ([('b', 0.05, 'burst_d'), ('v', 0.34, 'a')], sharp_fall),
    'che': ([('f', 0.1, 'sh'), ('v', 0.3, 'e')], sharp_fall),
    # Japanese
    'totsugeki': ([('b', 0.05, 'burst_t'), ('v', 0.09, 'o'), ('f', 0.08, 'ts'), ('v', 0.06, 'u'), ('b', 0.05, 'burst_g'),
                   ('v', 0.1, 'e'), ('b', 0.06, 'burst_k'), ('v', 0.55, 'i')], rise_fall),
    'banzai': ([('b', 0.05, 'burst_b'), ('v', 0.16, 'a'), ('v', 0.1, 'n'), ('f', 0.06, 'z'), ('v', 0.55, 'a>i')], rise_fall),
    'susume': ([('f', 0.09, 's'), ('v', 0.08, 'u'), ('f', 0.08, 's'), ('v', 0.08, 'u'), ('v', 0.07, 'n'), ('v', 0.38, 'e')], rise_fall),
    'ute': ([('v', 0.12, 'u'), ('b', 0.06, 'burst_t'), ('v', 0.32, 'e')], sharp_fall),
    'waa': ([('v', 0.08, 'u'), ('v', 0.9, 'u>a')], rise_fall),
    # without words
    'aa': ([('v', 0.7, 'a')], rise_fall),
    'hey': ([('f', 0.06, 'h'), ('v', 0.3, 'e>i')], sharp_fall),
    'oh': ([('f', 0.05, 'h'), ('v', 0.35, 'o')], sharp_fall),
}


def speaker(young=False):
    """A man's shouting voice: pitch, mouth size, how strained and breathy."""
    return {'f0': rng.uniform(175, 260) if not young else rng.uniform(220, 300), 'scale': rng.uniform(0.9, 1.08),
            'open_q': rng.uniform(0.36, 0.5), 'rough': rng.uniform(0.08, 0.35), 'breath': rng.uniform(0.35, 0.8)}


def say(word, who, stretch=1.0, pitch=1.0):
    parts, curve = WORDS[word]
    parts = [(k, d * (stretch if k == 'v' and i == len(parts) - 1 else 1.0) * rng.uniform(0.92, 1.08), w) for i, (k, d, w) in enumerate(parts)]
    f = who['f0'] * pitch
    return utter(parts, lambda t: f * curve(t), who['scale'], who['open_q'], who['rough'], who['breath'])


# ---- space

def band(x, lo=None, hi=None):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if lo:
        g /= np.sqrt(1 + (lo / np.maximum(f, 1)) ** 4)
    if hi:
        g /= np.sqrt(1 + (f / hi) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def room(st, wet=0.35, tail=0.9, slap=(0.09, 0.17, 0.31)):
    """Outdoors among houses: a few slap echoes off walls and a short diffuse tail, different left and right."""
    l, r = st
    n = len(l) + int(SR * (tail * 2 + 0.4))
    out = []
    for ch, x in enumerate((l, r)):
        y = np.zeros(n)
        y[:len(x)] = x
        ir_n = int(SR * tail * 2)
        t = np.arange(ir_n) / SR
        ir = np.random.default_rng(ch + 7).standard_normal(ir_n) * np.exp(-t / (tail / 3)) * np.clip(t / 0.02, 0, 1)
        ir = band(ir, 150, 3500)
        ir /= np.sqrt((ir ** 2).sum())
        m = 1 << int(np.ceil(np.log2(n + ir_n)))
        rev = np.fft.irfft(np.fft.rfft(y, m) * np.fft.rfft(ir, m), m)[:n]
        z = y + rev * wet * 3.0
        for i, d in enumerate(slap):
            k = int(SR * (d + 0.013 * ch * (i + 1)))
            z[k:] += band(y, hi=2500)[:n - k] * (0.28 / (i + 1))
        out.append(z)
    return np.array(out)


def far(st, dist):
    """Heard from further off: duller and with less of the low thump."""
    return np.array([band(x, 120 + 60 * dist, 7000 - 3800 * dist) for x in st])


def place(st, x, at, pan):
    k = int(at * SR)
    n = min(len(x), st.shape[1] - k)
    if n <= 0:
        return
    a = (pan + 1) * np.pi / 4
    st[0, k:k + n] += x[:n] * np.cos(a)
    st[1, k:k + n] += x[:n] * np.sin(a)


def crowd(word, men, sec, start=0.0, spread=0.35, stretch=1.0, lead=None, pitch=1.0, alt=None):
    """`men` voices shouting `word` (or now and then `alt`) at nearly the same moment."""
    st = np.zeros((2, int(SR * sec)))
    if lead:                    # an officer first, a little ahead of his men
        place(st, say(lead, speaker(), 1.1, pitch * 1.05) * 1.2, start, rng.uniform(-0.2, 0.2))
        start += 0.55
    for i in range(men):
        w = alt if alt and rng.random() < 0.3 else word
        x = say(w, speaker(rng.random() < 0.3), stretch * rng.uniform(0.85, 1.25), pitch * rng.uniform(0.95, 1.05))
        place(st, x * rng.uniform(0.35, 1.0), start + abs(rng.normal(0, spread)), rng.uniform(-0.8, 0.8))
    return st


def steps_run(sec, men):
    """Men running over earth: soft thuds, the rattle of kit."""
    st = np.zeros((2, int(SR * sec)))
    for _ in range(men):
        pan = rng.uniform(-0.9, 0.9)
        t = rng.uniform(0, 0.4)
        rate = rng.uniform(2.6, 3.4)
        gain = rng.uniform(0.3, 1.0)
        while t < sec - 0.2:
            k = int(SR * 0.09)
            e = np.exp(-np.arange(k) / SR / 0.018)
            x = band(rng.standard_normal(k), 80, 900) * e * 1.6 + band(rng.standard_normal(k), 1800, 6000) * e * 0.25
            if rng.random() < 0.3:          # a canteen or cartridge pouch
                kk = int(SR * 0.04)
                x[:kk] += band(rng.standard_normal(kk), 3000, 8000) * np.exp(-np.arange(kk) / SR / 0.006) * 0.4
            place(st, x * gain * rng.uniform(0.6, 1.0), t, pan)
            t += 1 / rate * rng.uniform(0.85, 1.15)
    return st


def shot(dist):
    n = int(SR * 0.5)
    x = rng.standard_normal(n)
    t = np.arange(n) / SR
    crack = band(x, 1200 - dist * 600, 9000 - dist * 6000) * np.exp(-t / (0.012 + dist * 0.01)) * (1.3 - dist * 0.8)
    body = band(x, 120, 1500 - dist * 700) * np.exp(-t / (0.05 + dist * 0.04))
    return (crack + body) * (1.0 - dist * 0.45)


# ---- the calls, on the trumpet of the sound font

def bugle(notes, bpm, name_tmp):
    """notes: (harmonic, beats) with harmonic 0 a rest. A bugle in B flat: harmonics 2..6 are B flat, F, B flat, D, F."""
    pitch = {2: 58, 3: 65, 4: 70, 5: 74, 6: 77, 8: 82}
    mid = mido.MidiFile(ticks_per_beat=480)
    tr = mido.MidiTrack()
    mid.tracks.append(tr)
    tr.append(mido.MetaMessage('set_tempo', tempo=mido.bpm2tempo(bpm)))
    tr.append(mido.Message('program_change', program=56, channel=0))
    tr.append(mido.Message('control_change', control=91, value=40, channel=0))
    wait = 0
    for h, beats in notes:
        ticks = int(beats * 480)
        if h == 0:
            wait += ticks
            continue
        vel = 112 if beats >= 1 else 100
        on = int(ticks * 0.86)
        tr.append(mido.Message('note_on', note=pitch[h], velocity=vel, time=wait, channel=0))
        tr.append(mido.Message('note_off', note=pitch[h], velocity=0, time=on, channel=0))
        wait = ticks - on
    tr.append(mido.Message('note_off', note=58, velocity=0, time=wait + 960, channel=0))
    mid.save(f'/tmp/{name_tmp}.mid')
    subprocess.run(['fluidsynth', '-ni', '-q', '-g', '0.8', '-r', str(SR), '-o', 'synth.reverb.active=0', '-o', 'synth.chorus.active=0',
                    '-F', f'/tmp/{name_tmp}.wav', SF, f'/tmp/{name_tmp}.mid'], check=True, stdout=subprocess.DEVNULL)
    raw = subprocess.run(['ffmpeg', '-loglevel', 'error', '-i', f'/tmp/{name_tmp}.wav', '-f', 'f32le', '-ac', '1', '-'], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, dtype='<f4').astype(float)
    n = len(x)
    t = np.arange(n) / SR
    x = x * (1 + 0.02 * smooth_noise(n, 5))               # a bugler's breath is not a keyboard
    x += band(rng.standard_normal(n), 2000, 7000) * np.abs(x) * 0.08
    return np.array([x, x])


# ---- writing

def save(name, st, lufs):
    """Stereo float -> ogg at the given loudness (EBU R128), so the files sit together in the mix."""
    st = st / max(np.abs(st).max(), 1e-9) * 0.7
    k = min(2000, st.shape[1])
    st[:, -k:] *= np.linspace(1, 0, k)
    raw = '/tmp/voice_raw.f32'
    st.T.astype('<f4').tofile(raw)
    src = ['-f', 'f32le', '-ar', str(SR), '-ac', '2', '-i', raw]
    rep = subprocess.run(['ffmpeg', '-hide_banner', *src, '-af', 'ebur128=peak=true', '-f', 'null', '-'], capture_output=True, text=True).stderr
    have = float(rep.split('Integrated loudness:')[1].split('I:')[1].split('LUFS')[0])
    peak = float(rep.split('True peak:')[1].split('Peak:')[1].split('dBFS')[0])
    db = min(lufs - have, -1.0 - peak)
    os.makedirs(OUT, exist_ok=True)
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', *src, '-af', f'volume={db}dB', '-c:a', 'libvorbis', '-q:a', '4', OUT + name + '.ogg'], check=True)
    print(name, f'{st.shape[1] / SR:.1f}s', f'{have + db:.1f} LUFS')


def finish(st, dist=0.4, wet=0.3):
    return room(far(st, dist), wet)


def make(name):
    if name.startswith('cn_charge'):          # 冲啊 / 杀, with a few of each
        v = int(name[-1])
        if v == 1:
            st = crowd('chong_a', 18, 3.2, 0.1, 0.25, 1.2, alt='sha_long')
        elif v == 2:
            st = crowd('sha', 14, 3.4, 0.05, 0.06, 0.7)          # 杀! 杀! 杀——: three cries, the gaps between them clear
            st += crowd('sha', 16, 3.4, 0.8, 0.06, 0.7, pitch=1.04)
            st += crowd('sha_long', 18, 3.4, 1.55, 0.1, 1.1, pitch=1.06)
            st[:, :] += steps_run(st.shape[1] / SR, 10)[:, :st.shape[1]] * 0.35
            save(name, finish(st, 0.35, 0.18), -20)
            return
        else:
            st = crowd('chong_a', 20, 3.6, 0.0, 0.3, 1.25, lead='chong_a', alt='aa')
        st[:, :] += steps_run(st.shape[1] / SR, 10)[:, :st.shape[1]] * 0.35
        save(name, finish(st, 0.35), -20)
    elif name.startswith('cn_hold'):         # 顶住! / 打!
        v = int(name[-1])
        st = np.zeros((2, int(SR * 1.8)))
        word = 'ding_zhu' if v == 1 else 'da'
        place(st, say(word, speaker(), 1.0, 1.05), 0.05, rng.uniform(-0.3, 0.3))
        for i in range(3):
            place(st, say(word, speaker(), 1.0) * rng.uniform(0.3, 0.6), 0.3 + rng.uniform(0, 0.35), rng.uniform(-0.8, 0.8))
        save(name, finish(st, 0.3, 0.25), -23)
    elif name.startswith('jp_charge'):        # 突撃 / 万歳 / わあ
        v = int(name[-1])
        if v == 1:
            st = crowd('waa', 20, 3.4, 0.1, 0.3, 1.2, lead='totsugeki', alt='aa')
        elif v == 2:
            st = crowd('banzai', 18, 4.6, 0.05, 0.12, 1.2)
            st += crowd('banzai', 22, 4.6, 1.5, 0.14, 1.5, pitch=1.05)
        else:
            st = crowd('waa', 18, 3.4, 0.1, 0.3, 1.2, lead='susume', alt='aa')
        st[:, :] += steps_run(st.shape[1] / SR, 10)[:, :st.shape[1]] * 0.35
        save(name, finish(st, 0.4), -21)
    elif name.startswith('jp_hold'):          # 撃て!
        st = np.zeros((2, int(SR * 1.6)))
        place(st, say('ute', speaker(), 1.0, 1.05), 0.05, rng.uniform(-0.3, 0.3))
        place(st, say('ute', speaker(), 1.0) * 0.5, 0.45 + rng.uniform(0, 0.2), rng.uniform(-0.8, 0.8))
        save(name, finish(st, 0.35, 0.25), -24)
    elif name.startswith('din'):              # a unit falling back in confusion: shouts every way, running, scattered shots
        cn = 'cn' in name
        sec = 4.5
        st = steps_run(sec, 14) * 1.8
        cries = ['hey', 'oh', 'aa'] + (['che', 'che'] if cn else ['hey'])
        for i in range(9):
            w = cries[rng.integers(len(cries))]
            at = 0.1 + i * (sec - 1.4) / 9 + rng.uniform(0, 0.35)          # spread over the whole time, the first at once
            place(st, say(w, speaker(rng.random() < 0.4), rng.uniform(0.6, 1.3), rng.uniform(0.9, 1.15)) * rng.uniform(0.25, 0.8),
                  at, rng.uniform(-0.9, 0.9))
        for i in range(6):
            place(st, shot(rng.uniform(0.3, 1.0)) * rng.uniform(0.3, 0.7), rng.uniform(0.2, sec - 0.6), rng.uniform(-0.9, 0.9))
        t = np.arange(st.shape[1]) / SR
        st *= np.clip(t / 0.3, 0, 1) * np.clip((sec - t) / 1.2, 0, 1)
        save(name, finish(st, 0.45, 0.35), -24)
    elif name == 'bugle_cn':
        # an original charge call: a rising call, three times the repeated note, a held top note
        notes = [(3, 0.5), (4, 0.5), (5, 0.5), (6, 1.0), (0, 0.25), (5, 0.25), (6, 0.25), (6, 0.25), (6, 0.25), (6, 0.25), (5, 0.25), (4, 0.25),
                 (5, 0.25), (6, 0.25), (6, 0.25), (6, 0.25), (6, 0.25), (8, 1.5)]
        st = bugle(notes, 132, 'bugle_cn')
        save(name, finish(st, 0.5, 0.45), -22)
    elif name == 'bugle_jp':
        # another original call, in a different shape: falling triplets, ending low and long
        notes = [(4, 0.33), (4, 0.33), (4, 0.34), (5, 0.5), (4, 0.5), (6, 0.33), (6, 0.33), (6, 0.34), (5, 0.5), (4, 0.5),
                 (3, 0.33), (4, 0.33), (5, 0.34), (6, 0.5), (5, 0.25), (4, 0.25), (3, 1.5)]
        st = bugle(notes, 120, 'bugle_jp')
        save(name, finish(st, 0.6, 0.5), -24)


ALL = ['cn_charge1', 'cn_charge2', 'cn_charge3', 'cn_hold1', 'cn_hold2', 'jp_charge1', 'jp_charge2', 'jp_charge3', 'jp_hold1',
       'din_cn', 'din_jp', 'bugle_cn', 'bugle_jp']

if __name__ == '__main__':
    for nm in sys.argv[1:] or ALL:
        rng = np.random.default_rng(sum(map(ord, nm)) * 7919)     # every file has its own fixed seed
        make(nm)
