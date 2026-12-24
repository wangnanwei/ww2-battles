"""Writes the background music (original compositions) and renders it to assets/music/*.ogg.
Needs: mido, fluidsynth, ffmpeg and FluidR3_GM.sf2 (Frank Wen, MIT licence).
Every piece is rendered twice in a row and the second pass is kept, so that the end runs into the beginning."""
import os, random, re, subprocess, sys
import mido
import numpy as np

SF = "/usr/share/sounds/sf2/FluidR3_GM.sf2"
TPB = 480
INSTR = {"piano": 0, "strings": 48, "slow": 49, "cello": 42, "bass": 43, "horn": 60, "oboe": 68, "timp": 47, "pizz": 45, "violin": 40, "choir": 52, "harp": 46}
PAN = {"piano": 58, "strings": 50, "slow": 64, "cello": 80, "bass": 84, "horn": 42, "oboe": 60, "timp": 70, "pizz": 74, "violin": 44, "choir": 64, "harp": 40}
STEP = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def n(s):
    m = re.match(r"([A-G])([#b]?)(-?\d)", s)
    return STEP[m[1]] + {"#": 1, "b": -1, "": 0}[m[2]] + 12 * (int(m[3]) + 1)


class Piece:
    def __init__(self, bpm, bars, seed):
        self.bpm, self.beats, self.ev, self.r = bpm, bars * 4, [], random.Random(seed)

    def note(self, inst, beat, dur, pitch, vel):
        t = beat + self.r.uniform(0, 0.025)
        self.ev.append((t, inst, n(pitch) if isinstance(pitch, str) else pitch, max(1, min(127, int(vel + self.r.uniform(-3, 3)))), dur))

    def line(self, inst, bar, text, vel, legato=1.02):
        """'D4:2 F4:1 -:1' = pitch:beats, '-' is a rest"""
        t = bar * 4.0
        for w in text.split():
            p, d = w.split(":")
            d = float(d)
            if p != "-":
                swell = 6 if d >= 2 else 0
                self.note(inst, t, d * legato, p, vel + swell)
            t += d

    def chords(self, inst, bar, text, vel, length=4.0):
        """one chord a bar, notes joined by '+'; '.' holds the last one"""
        cs = text.split()
        i = 0
        while i < len(cs):
            k = 1
            while i + k < len(cs) and cs[i + k] == ".":
                k += 1
            if cs[i] != "-":
                for p in cs[i].split("+"):
                    self.note(inst, (bar + i) * 4, k * length + 0.15, p, vel)
            i += k

    def pulse(self, inst, bar, roots, vel, pattern):
        for i, p in enumerate(roots.split()):
            for b, d, v, up in pattern:
                self.note(inst, (bar + i) * 4 + b, d, n(p) + up, vel * v)

    def render(self, out, gain, lufs):
        mid = mido.MidiFile(ticks_per_beat=TPB)
        meta = mido.MidiTrack(); mid.tracks.append(meta)
        meta.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(self.bpm)))
        names = sorted({e[1] for e in self.ev})
        for ch, name in enumerate(names):
            c = ch if ch < 9 else ch + 1
            tr = mido.MidiTrack(); mid.tracks.append(tr)
            tr.append(mido.Message("program_change", channel=c, program=INSTR[name]))
            tr.append(mido.Message("control_change", channel=c, control=10, value=PAN[name]))
            tr.append(mido.Message("control_change", channel=c, control=91, value=88))
            ms = []
            for rep in range(2):
                for t, i, p, v, d in self.ev:
                    if i == name:
                        a = (t + rep * self.beats) * TPB
                        ms += [(int(a), 1, p, v), (int(a + d * TPB), 0, p, 0)]
            ms.sort()
            last = 0
            for t, on, p, v in ms:
                tr.append(mido.Message("note_on" if on else "note_off", channel=c, note=p, velocity=v, time=t - last))
                last = t
        mid.save("/tmp/m.mid")
        subprocess.run(["fluidsynth", "-ni", "-q", "-g", str(gain), "-r", "44100", "-o", "synth.reverb.room-size=0.85", "-o", "synth.reverb.level=0.75",
                        "-o", "synth.reverb.width=1.0", "-o", "synth.chorus.active=0", "-F", "/tmp/m.wav", SF, "/tmp/m.mid"], check=True, stdout=subprocess.DEVNULL)
        long = self.beats * 60 / self.bpm
        # one fixed gain (no compressor), so that the two ends of the loop match
        raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", "/tmp/m.wav", "-af", "highpass=f=28,lowpass=f=9000", "-f", "f32le", "-ac", "2", "-"],
                             capture_output=True, check=True).stdout
        x = np.frombuffer(raw, np.float32).reshape(-1, 2)
        k, f = round(long * 44100), 44100
        y = x[k:2 * k].copy()
        w = np.linspace(0, 1, f)[:, None] ** 2
        y[-f:] = y[-f:] * (1 - w) + x[k - f:k] * w      # finish as the first pass did, right before y[0]
        y.tofile("/tmp/m.f32")
        src = ["-f", "f32le", "-ar", "44100", "-ac", "2", "-i", "/tmp/m.f32"]
        rep = subprocess.run(["ffmpeg", "-hide_banner", *src, "-af", "ebur128=peak=true", "-f", "null", "-"], capture_output=True, text=True).stderr
        i = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", rep)[-1]); pk = float(re.findall(r"Peak:\s+(-?[\d.]+) dBFS", rep)[-1])
        db = min(lufs - i, -1.5 - pk)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", *src, "-af", f"volume={db}dB", "-c:a", "libvorbis", "-q:a", "4", out], check=True)
        print(f"{out}: {long:.0f} s, {i + db:.1f} LUFS, peak {pk + db:.1f} dB, {os.path.getsize(out) // 1024} KB")


def menu():
    p = Piece(58, 28, 1)
    a = "D3+A3+D4+F4 . Bb2+F3+D4+F4 . G2+G3+Bb3+D4 . A2+E3+A3+D4 A2+E3+A3+C#4"
    p.chords("slow", 0, a, 46)
    p.chords("bass", 0, "D2 . Bb1 . G1 . A1 .", 50)
    p.line("piano", 0, "A4:1.5 D5:0.5 C5:2 A4:4 F4:1.5 G4:0.5 A4:2 F4:4 D4:1.5 F4:0.5 G4:2 Bb4:3 A4:1 E4:4 E4:4", 44)
    p.line("cello", 8, "D3:3 F3:1 G3:3 A3:1 C4:2 A3:1 G3:1 F3:4 G3:3 A3:1 F3:2 D3:2 E3:3 D3:1 A2:4", 70)
    p.chords("slow", 8, "D3+F3+A3 C3+E3+G3 Bb2+D3+F3 F3+A3+C4 G2+Bb2+D3 D3+F3+A3 A2+D3+E3 A2+C#3+E3", 42)
    p.chords("bass", 8, "D2 C2 Bb1 F1 G1 D2 A1 .", 48)
    p.line("violin", 16, "A4:3 C5:1 D5:3 C5:1 A4:2 G4:1 F4:1 G4:4 A4:3 G4:1 F4:2 D4:2 E4:3 F4:1 D4:4", 56)
    p.line("cello", 16, "F3:4 E3:4 D3:4 C3:4 Bb2:4 A2:4 G2:4 A2:4", 58)
    p.chords("strings", 16, "D3+A3+D4 C3+G3+C4 Bb2+F3+D4 F3+A3+C4 Bb2+F3+D4 D3+A3+D4 G2+D3+Bb3 A2+E3+A3", 44)
    p.chords("horn", 20, "F3+Bb3 F3+A3 D3+G3 E3+A3", 40)
    p.chords("bass", 16, "D2 C2 Bb1 F1 Bb1 D2 G1 A1", 52)
    p.chords("slow", 24, "D3+A3+D4 . Bb2+F3+D4 A2+E3+A3", 40)
    p.chords("bass", 24, "D2 . Bb1 A1", 46)
    p.line("piano", 24, "D4:1.5 A4:0.5 F4:2 D4:4 F4:1.5 D4:0.5 Bb3:2 A3:4", 40)
    for b in (0, 8, 16, 20, 24):
        p.note("timp", b * 4, 2, "D2", 40)
    p.render("assets/music/menu.ogg", 0.5, -20)


def day():
    p = Piece(66, 48, 2)
    low = [(0, 1.4, 1.0, 0), (1.5, 0.45, 0.72, 0), (2, 0.9, 0.85, 7), (3, 0.45, 0.66, 0), (3.5, 0.45, 0.72, 0)]
    soft = [(0, 1.8, 1.0, 0), (2, 0.9, 0.7, 7), (3.5, 0.4, 0.6, 0)]
    A, B, C = "D2 D2 Bb1 Bb1 G1 G1 A1 A1", "D2 C2 Bb1 F2 G1 D2 A1 A1", "Bb1 C2 D2 D2 G1 Bb1 A1 A1"
    # 1  low figure alone, held strings far away
    p.pulse("pizz", 0, A, 58, low)
    p.chords("slow", 0, "D3+A3 . D3+Bb3 . D3+G3 . E3+A3 C#3+A3", 38)
    # 2  the cello has the tune
    p.pulse("pizz", 8, B, 56, low)
    p.chords("slow", 8, "D3+F3+A3 E3+G3+C4 D3+F3+Bb3 F3+A3+C4 D3+G3+Bb3 D3+F3+A3 D3+E3+A3 C#3+E3+A3", 38)
    p.line("cello", 8, "A3:2.5 G3:0.5 F3:1 G3:3 E3:1 D3:2.5 F3:0.5 G3:1 A3:4 Bb3:2.5 A3:0.5 G3:1 F3:2 D3:2 E3:3 F3:1 E3:4", 55)
    # 3  horns, more weight
    p.pulse("cello", 16, C, 36, low)
    p.chords("strings", 16, "D3+F3+Bb3 E3+G3+C4 F3+A3+D4 . D3+G3+Bb3 D3+F3+Bb3 E3+A3+D4 E3+A3+C#4", 39)
    p.chords("bass", 16, C, 41)
    p.line("horn", 16, "F3:3 G3:1 G3:3 C4:1 A3:4 -:2 A3:1 C4:1 Bb3:3 A3:1 F3:3 G3:1 A3:4 A3:4", 49)
    # 4  nearly nothing: piano over a held bass
    p.chords("bass", 24, "D2 . . . Bb1 . A1 .", 42)
    p.chords("slow", 24, "D3+A3 . C3+A3 . Bb2+F3 . A2+E3 .", 34)
    p.line("piano", 24, "D4:1 F4:1 A4:2 G4:3 F4:1 E4:1 G4:1 C5:2 A4:4 F4:1 D4:1 Bb3:2 D4:4 E4:2 C#4:2 A3:4", 44)
    # 5  tune again, oboe above, cello answers
    p.pulse("pizz", 32, B, 54, soft)
    p.chords("strings", 32, "D3+F3+A3 E3+G3+C4 D3+F3+Bb3 F3+A3+C4 D3+G3+Bb3 D3+F3+A3 D3+E3+A3 C#3+E3+A3", 42)
    p.line("oboe", 32, "A4:2.5 G4:0.5 F4:1 G4:4 F4:2.5 G4:0.5 A4:1 C5:4 D5:2.5 C5:0.5 Bb4:1 A4:4 G4:3 F4:1 E4:4", 48)
    p.line("cello", 32, "-:4 C3:2 E3:2 -:4 F3:2 C3:2 -:4 D3:2 A2:2 -:4 A2:4", 56)
    # 6  back to the low figure
    p.pulse("pizz", 40, A, 54, low)
    p.chords("slow", 40, "D3+A3 . D3+F3+Bb3 . D3+G3 . E3+A3 E3+A3", 36)
    p.line("horn", 42, "D3:4 F3:4 D3:4 Bb2:4 A2:8", 38)
    for b in range(0, 48, 4):
        if not 24 <= b < 32:
            p.note("timp", b * 4, 1.5, "D2" if b % 8 == 0 else "G2", 38 if b < 16 or b >= 40 else 48)
    for b in (15, 23, 39):
        for k in range(8):
            p.note("timp", b * 4 + 2 + k * 0.25, 0.25, "A2", 14 + k * 2)
    p.render("assets/music/day.ogg", 0.5, -21)


def night():
    p = Piece(52, 32, 3)
    p.chords("slow", 0, "D3+A3+E4 . Bb2+F3+C4 . G2+D3+A3 . A2+E3+Bb3 A2+E3+A3", 36)
    p.chords("bass", 0, "D2 . Bb1 . G1 . A1 .", 44)
    p.line("piano", 0, "-:2 A4:2 E5:4 -:2 F4:2 C5:4 -:2 D4:2 A4:4 -:2 E4:2 A4:4", 38)
    p.chords("slow", 8, "D3+A3+D4 C3+G3+D4 Bb2+F3+D4 . G2+D3+Bb3 . A2+E3+A3 .", 36)
    p.chords("bass", 8, "D2 C2 Bb1 . G1 . A1 .", 44)
    p.line("cello", 8, "-:2 A2:2 D3:3 E3:1 F3:6 E3:2 D3:3 C3:1 D3:4 A2:8", 46)
    p.line("harp", 8, "-:3 D5:1 -:3 C5:1 -:3 A4:1 -:4 -:3 G4:1 -:4 -:3 E4:1 -:4", 36)
    p.chords("choir", 16, "D4+A4 . C4+G4 . Bb3+F4 . A3+E4 .", 26)
    p.chords("slow", 16, "D3+A3 . C3+G3 . Bb2+F3 . A2+E3 .", 34)
    p.chords("bass", 16, "D2 . C2 . Bb1 . A1 .", 42)
    p.line("piano", 16, "D4:1 A4:3 -:4 E4:1 G4:3 -:4 F4:1 D5:3 -:4 E4:1 C#5:3 -:4", 36)
    p.line("cello", 24, "D3:4 F3:3 E3:1 D3:4 C3:4 Bb2:4 D3:4 A2:8", 50)
    p.chords("slow", 24, "D3+A3+F4 . G2+D3+Bb3 C3+G3+E4 Bb2+F3+D4 G2+D3+Bb3 A2+E3+A3 .", 34)
    p.chords("bass", 24, "D2 . G1 C2 Bb1 G1 A1 .", 42)
    for b in (0, 8, 16, 24):
        p.note("timp", b * 4, 2, "D2", 28)
    p.render("assets/music/night.ogg", 0.5, -23)


os.makedirs("assets/music", exist_ok=True)
for f in (menu, day, night):
    if len(sys.argv) < 2 or f.__name__ in sys.argv[1:]:
        f()
