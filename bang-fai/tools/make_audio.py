"""Synthesises every sound in the game from scratch (no samples, so no licences to clear).
Run:  python3 tools/make_audio.py   (needs numpy and ffmpeg)"""
import numpy as np, wave, subprocess, os
SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
rng = np.random.default_rng(7)

def T(d): return np.arange(int(SR * d)) / SR
def noise(d): return rng.uniform(-1, 1, int(SR * d))
def env(d, a=0.005, k=6.0):
    t = T(d); return np.minimum(1, t / a) * np.exp(-k * t / d)
def sweep(f0, f1, d, curve=1.0):
    t = T(d) / d; f = f0 + (f1 - f0) * t ** curve
    return np.cumsum(f) / SR * 2 * np.pi
def lp(x, fc):
    fc = np.broadcast_to(fc, x.shape); a = 1 - np.exp(-2 * np.pi * fc / SR)
    y = np.empty_like(x); s = 0.0
    for i in range(len(x)):
        s += a[i] * (x[i] - s); y[i] = s
    return y
def hp(x, fc): return x - lp(x, fc)
def reson(x, f, q):
    f = np.broadcast_to(f, x.shape); y = np.zeros_like(x); y1 = y2 = 0.0
    r = np.exp(-np.pi * f / q / SR); c = 2 * r * np.cos(2 * np.pi * f / SR); g = 1 - r
    for i in range(len(x)):
        v = g[i] * x[i] + c[i] * y1 - r[i] * r[i] * y2; y2 = y1; y1 = v; y[i] = v
    return y
def save(name, x, peak=0.85):
    x = np.asarray(x, float); x = x / (np.max(np.abs(x)) + 1e-9) * peak
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
def loopify(x, f=0.25):
    n = int(SR * f); r = np.linspace(0, 1, n); y = x[:-n].copy()
    y[:n] = y[:n] * r + x[-n:] * (1 - r); return y
def at(buf, x, t):
    i = int(t * SR); n = min(len(x), len(buf) - i)
    if n > 0: buf[i:i + n] += x[:n]
def voice(f0, f1, d, form, k=3.0):
    """Little cartoon voice: buzzy source through two vowel formants."""
    ph = sweep(f0, f1, d) + 0.25 * np.sin(2 * np.pi * 6 * T(d))
    src = np.sign(np.sin(ph)) * 0.5 + (ph / np.pi % 2 - 1) * 0.5
    t = T(d) / d
    a = reson(src, form[0] + (form[2] - form[0]) * t, 7) + 0.7 * reson(src, form[1] + (form[3] - form[1]) * t, 9)
    return a * env(d, 0.015, k)

# --- impacts
save("bump", np.sin(sweep(210, 90, .22)) * env(.22, .001, 9) + .5 * lp(noise(.22), 1800) * env(.22, .001, 18) + .35 * np.sin(sweep(520, 480, .22)) * env(.22, .001, 14))
save("grab", np.sin(sweep(300, 620, .09)) * env(.09, .003, 4) + .2 * hp(noise(.09), 2500) * env(.09, .001, 10), .6)
save("letgo", np.sin(sweep(520, 240, .11)) * env(.11, .003, 4), .55)
save("jump", np.sin(sweep(260, 560, .16)) * env(.16, .005, 4), .5)
save("step", lp(noise(.07), 900) * env(.07, .002, 7), .4)
save("squelch", reson(noise(.16), np.linspace(300, 900, int(SR * .16)), 4) * env(.16, .01, 4), .5)
save("pop", hp(noise(.35), 500) * env(.35, .001, 16) + np.sin(sweep(300, 60, .35)) * env(.35, .001, 10))
b = lp(noise(1.6), np.geomspace(5000, 120, int(SR * 1.6))) * env(1.6, .001, 5) * 1.6 + np.sin(sweep(110, 28, 1.6, .4)) * env(1.6, .002, 5)
save("boom", np.tanh(b * 2.2), .95)
p = sum(np.sin(2 * np.pi * f * T(.5)) * env(.5, .001, k) for f, k in [(1370, 14), (2110, 18), (2890, 20), (3650, 26)]) + 1.5 * hp(noise(.5), 1500) * env(.5, .001, 22)
for q in (.05, .09, .15): at(p, np.sin(2 * np.pi * rng.uniform(1500, 3500) * T(.1)) * env(.1, .001, 8) * .7, q)
save("pot", p, .7)
save("splash", lp(noise(.9), np.geomspace(6000, 500, int(SR * .9))) * env(.9, .01, 5) + .4 * reson(noise(.9), np.linspace(400, 1300, int(SR * .9)), 6) * env(.9, .05, 5))
save("sizzle", hp(noise(1.1), 3000) * env(1.1, .02, 4) * (0.6 + .4 * np.sin(2 * np.pi * 17 * T(1.1))), .6)
# --- voices
save("oof", voice(330, 170, .32, (650, 1100, 350, 800)), .8)
save("waah", voice(300, 620, .9, (500, 1000, 850, 1500), 1.2) , .8)
save("hey", voice(260, 380, .28, (450, 1900, 550, 1700), 2.0), .8)
m = voice(120, 96, 1.2, (300, 700, 480, 900), 1.0) + .3 * voice(60, 50, 1.2, (200, 600, 300, 700), 1.0)
save("moo", m, .8)
c = np.zeros(int(SR * .75))
for t0, f in [(0, 700), (.13, 760), (.26, 720), (.42, 1050)]: at(c, voice(f, f * 1.25, .1 if f < 1000 else .28, (1100, 2300, 1300, 2600), 3), t0)
save("cluck", c, .5)
# --- crowd: many little voices + filtered noise
def crowd(d, up):
    x = lp(hp(noise(d), 400), 2200) * .5
    for _ in range(46):
        dd = rng.uniform(.5, 1.2); f = rng.uniform(170, 420)
        at(x, voice(f, f * (rng.uniform(1.1, 1.5) if up else rng.uniform(.55, .75)), dd, (600, 1200, 800, 1300) if up else (650, 1050, 400, 800), 1.5) * .5, rng.uniform(0, d - dd - .05) ** 1.0)
    return x * np.minimum(1, T(d) / .15) * np.minimum(1, (d - T(d)) / .8)
save("cheer", crowd(3.2, True)); save("aww", crowd(2.0, False))
# --- rocket
f = hp(noise(1.5), 2500) * (.45 + .55 * lp(np.abs(noise(1.5)), 40) * 6)
for _ in range(60): at(f, hp(noise(.02), 1000) * env(.02, .0005, 6) * rng.uniform(.6, 2), rng.uniform(0, 1.4))
save("fuse", loopify(f), .6)
r = lp(noise(2.3), 900) * 1.4 + .6 * np.tanh(3 * lp(noise(2.3), 160) * 4) + .25 * hp(noise(2.3), 2500)
save("roar", loopify(np.tanh(r * 1.6), .3), .9)
save("beep", np.sign(np.sin(2 * np.pi * 660 * T(.12))) * env(.12, .002, 3), .35)
save("go", np.sign(np.sin(2 * np.pi * 1320 * T(.35))) * env(.35, .002, 3), .35)
save("click", np.sin(sweep(900, 1200, .05)) * env(.05, .001, 5), .4)
save("warn", (np.sign(np.sin(sweep(700, 950, .16))) * env(.16, .004, 2)), .35)

# --- music: a lam-style groove. khaen (free-reed mouth organ) drone + phin (lute) + drum + ching
BPM = 124.0; B = 60 / BPM; BARS = 16; L = BARS * 4 * B
buf = np.zeros(int(SR * (L + 1.5)))
A = 220.0; SC = [0, 3, 5, 7, 10]
def hz(deg): o, i = divmod(deg, 5); return A * 2 ** ((SC[i] + 12 * o) / 12)
def khaen(f, d):
    t = T(d); x = sum(np.sin(2 * np.pi * f * h * t * (1 + dt)) / h ** .9 for h in range(1, 9) for dt in (0, .0022))
    return x * np.minimum(1, t / .025) * np.minimum(1, (d - t) / .04) * (1 + .12 * np.sin(2 * np.pi * 5.5 * t)) * .05
def pluck(f, d=.55):
    n = int(SR / f); s = rng.uniform(-1, 1, n); out = np.empty(int(SR * d))
    for i in range(len(out)):
        out[i] = s[i % n]; s[i % n] = .5 * (s[i % n] + s[(i + 1) % n]) * .996
    return out * np.minimum(1, (d - T(d)) / .05) * .42
def drum(f, d=.28): return np.sin(sweep(f * 1.7, f, d, .3)) * env(d, .001, 7) * .7 + lp(noise(d), 2500) * env(d, .001, 30) * .3
def ching(op): d = .45 if op else .08; return sum(np.sin(2 * np.pi * q * T(d)) for q in (3150, 4720, 6810)) * env(d, .001, 5) * .05
hook = [[0, 2, 3, 2, 4, 3, 2, 0], [2, 3, 4, 5, 4, 3, 2, 3], [5, 4, 3, 4, 5, 7, 5, 4], [3, 2, 0, 2, 3, 2, 0, 0]]
lead = [[5, None, 7, 5, 4, None, 3, 4], [5, 4, 3, None, 2, 3, 4, None], [7, None, 8, 7, 5, 4, 5, None], [4, 3, 2, 3, 0, None, 0, None]]
for b in range(BARS):
    t0 = b * 4 * B
    for q in range(4):
        for deg, g in ((0, 1), (3, .7)): at(buf, khaen(hz(deg), B * .46) * g, t0 + q * B); at(buf, khaen(hz(deg), B * .3) * g * .7, t0 + (q + .5) * B)
        at(buf, ching(q % 2 == 1), t0 + (q + .5) * B)
    for i, st in enumerate([0, 1.5, 2, 3, 3.5]): at(buf, drum(82 if i in (0, 2) else 150), t0 + st * B)
    if b % 4 == 3:
        for st in (2.5, 2.75, 3.25): at(buf, drum(210, .16) * .8, t0 + st * B)
    for i, deg in enumerate(hook[b % 4]): at(buf, pluck(hz(deg) * (1 if b < 8 else 1)), t0 + i * B / 2)
    if b >= 4:
        for i, deg in enumerate(lead[b % 4]):
            if deg is not None: at(buf, khaen(hz(deg) * 2, B * .5 * (1.7 if i < 7 and lead[b % 4][i + 1] is None else .95)) * 1.5, t0 + i * B / 2)
n = int(SR * L); tail = buf[n:]; buf = buf[:n]; buf[:len(tail)] += tail
save("music", np.tanh(buf * 1.3), .8)
def jingle(degs, step, up):
    x = np.zeros(int(SR * (len(degs) * step + 1)))
    for i, dg in enumerate(degs): at(x, khaen(hz(dg) * 2, step * (3 if i == len(degs) - 1 else 1)) * 2, i * step); at(x, pluck(hz(dg) * 2, .5), i * step)
    return x
save("win", jingle([0, 2, 3, 5, 3, 5, 7, 10], .13, True)); save("lose", jingle([5, 4, 3, 2, 0, -2, -5], .19, False))
for nme in ("music", "cheer"):
    p = os.path.join(OUT, nme)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", p + ".wav", "-c:a", "libvorbis", "-q:a", "4", p + ".ogg"], check=True); os.remove(p + ".wav")

# --- story, weather and hazards (added after the music so earlier sounds stay identical)
save("blip", voice(250, 235, .075, (520, 1300, 600, 1200), 1.5), .5)
x = np.zeros(int(SR * .5))
for i in range(9): at(x, voice(150 + i * 9, 170 + i * 9, .035, (500, 1200, 700, 1500), 2.5), .02 + i * .034)
save("ribbit", x, .6)
b = lp(noise(2.6), np.geomspace(1400, 70, int(SR * 2.6))) * env(2.6, .01, 4)
for q in (.18, .4, .75): at(b, lp(noise(1.2), 300) * env(1.2, .02, 5) * 1.3, q)
save("thunder", np.tanh(b * 5), .9)
w = reson(noise(3.3), 420 + 160 * np.sin(2 * np.pi * T(3.3) / 3.0), 3) + .5 * lp(noise(3.3), 350)
save("wind", loopify(w, .3), .8)
save("rain", loopify(hp(lp(noise(2.3), 6500), 900), .3), .45)
save("whoosh", reson(noise(.4), np.linspace(400, 1500, int(SR * .4)), 3) * np.sin(np.pi * T(.4) / .4), .6)
