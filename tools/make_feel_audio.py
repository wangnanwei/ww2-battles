"""Sounds that give the fighting its weight: a ragged rifle volley, a light machine-gun burst, a heavy close impact,
the rolling echo of a distant blast, and earth and stones falling back after it. All synthesized here, nothing recorded.
Run from the project folder: python3 tools/make_feel_audio.py. Needs numpy only (writes 16-bit wav files).
"""
import wave
import numpy as np

SR = 44100
rng = np.random.default_rng(1937)


def noise(sec):
    return rng.standard_normal(int(SR * sec))


def band(x, lo=None, hi=None):
    """A soft band filter done in the frequency domain (fourth-order slopes)."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if lo:
        g /= np.sqrt(1 + (lo / np.maximum(f, 1)) ** 4)
    if hi:
        g /= np.sqrt(1 + (f / hi) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def env(n, tau, attack=0.0008):
    t = np.arange(n) / SR
    return np.exp(-t / tau) * np.clip(t / attack, 0, 1)


def thump(sec, f0, f1, tau):
    t = np.arange(int(SR * sec)) / SR
    f = f1 + (f0 - f1) * np.exp(-t / 0.05)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau)


def put(out, x, at):
    k = int(at * SR)
    n = min(len(x), len(out) - k)
    if n > 0:
        out[k:k + n] += x[:n]


def echo(x, taps, hi=1800):
    """Copies of the sound coming back from houses and tree lines, duller each time."""
    out = np.concatenate([x, np.zeros(int(SR * max(a for a, _ in taps)) + 1)])
    soft = band(x, hi=hi)
    for a, g in taps:
        put(out, soft * g, a)
    return out


def save(name, x, peak=0.9):
    x = np.tanh(x / np.abs(x).max() * 1.6)
    x = x / np.abs(x).max() * peak
    k = min(1200, len(x))
    x[-k:] *= np.linspace(1, 0, k)
    w = wave.open(f'assets/audio/{name}.wav', 'wb')
    w.setparams((1, 2, SR, 0, 'NONE', ''))
    w.writeframes((x * 32767).astype('<i2').tobytes())
    w.close()


def shot(dist):
    """One rifle shot; dist 0 is close, 1 is a hundred metres off: duller, softer, with more of the room in it."""
    x = noise(0.5)
    crack = band(x, 1200 - dist * 600, 9000 - dist * 6000) * env(len(x), 0.012 + dist * 0.01) * (1.3 - dist * 0.8)
    body = band(x, 120, 1500 - dist * 700) * env(len(x), 0.05 + dist * 0.04)
    return (crack + body) * (1.0 - dist * 0.45)


# a company firing: shots that do not come together, near ones and far ones, then the valley answers
out = np.zeros(int(SR * 2.2))
t = 0.0
for i in range(13):
    put(out, shot(rng.uniform(0.0, 0.9)), t)
    t += rng.uniform(0.025, 0.11)
save('volley', echo(out, [(0.12, 0.3), (0.27, 0.2), (0.55, 0.1)]), 0.85)

# a light machine gun, eight rounds at about eight a second, the last ones a little looser
out = np.zeros(int(SR * 1.7))
t = 0.0
for i in range(8):
    x = noise(0.2)
    y = band(x, 600, 6500) * env(len(x), 0.018) * 1.2 + band(x, 90, 900) * env(len(x), 0.04) + thump(0.2, 160, 70, 0.03) * 0.5
    put(out, y * rng.uniform(0.85, 1.0), t)
    t += 0.118 + rng.uniform(-0.01, 0.015) + i * 0.002
save('mg_burst', echo(out, [(0.1, 0.32), (0.24, 0.18)]), 0.8)

# a heavy shell or bomb landing close: the crack of the burst, a deep blow in the chest, the air pushed away
d = 2.6
x = noise(d)
crack = band(x, 1400, 7000) * env(len(x), 0.018) * 1.3
blow = band(x, 20, 600) * env(len(x), 0.5, 0.002) * 2.0
low = thump(d, 75, 24, 0.55) * 1.6
air = band(noise(d), 150, 1200) * env(int(SR * d), 0.25, 0.01) * 0.5
save('crump', echo(crack + blow + low + air, [(0.18, 0.35), (0.45, 0.2)], 1200), 0.95)

# far away: the same blast coming back off the town, as a long low roll
d = 3.4
x = noise(d)
t = np.arange(len(x)) / SR
roll = band(x, 25, 380) * (np.clip(t / 0.25, 0, 1) * np.exp(-t / 0.9)) * (0.75 + 0.25 * np.sin(2 * np.pi * 2.3 * t + 1))
save('rumble', roll + thump(d, 55, 30, 0.8) * 0.5, 0.7)

# earth and stones falling back on the ground and roofs, a scatter of small hits
out = np.zeros(int(SR * 1.6))
for i in range(70):
    at = 0.05 + rng.beta(1.6, 3.2) * 1.3
    n = int(SR * 0.05)
    y = band(noise(0.05), 300, 4200) * env(n, rng.uniform(0.004, 0.012)) * rng.uniform(0.2, 1.0)
    put(out, y, at)
out += band(noise(1.6), 80, 700) * env(int(SR * 1.6), 0.35, 0.08) * 0.35
save('debris', out, 0.6)
