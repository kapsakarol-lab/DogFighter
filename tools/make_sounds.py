"""Makes the placeholder sound effects in assets/sounds. Needs numpy."""
import numpy as np, wave
R = 22050
rng = np.random.default_rng(7)
def t(s): return np.arange(int(R * s)) / R
def noise(s): return rng.uniform(-1, 1, int(R * s))
def low(x, k):  # smooth: bigger k = duller
    return np.convolve(x, np.ones(k) / k, "same")
def save(name, x, peak=0.85):
    x = x / np.max(np.abs(x)) * peak
    with wave.open(f"assets/sounds/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(R)
        w.writeframes((x * 32767).astype("<i2").tobytes())
def loop(x, fade=3000):  # blend the end into the start so it repeats cleanly
    r = np.linspace(0, 1, fade); y = x[:-fade].copy(); y[:fade] = y[:fade] * r + x[-fade:] * (1 - r); return y
a = t(.13); save("gun", (low(noise(.13), 3) + .8 * np.sin(2*np.pi*(170*a - 420*a*a))) * np.exp(-a * 42))
a = t(.12); save("hit", (low(noise(.12), 2) * .6 + np.sin(2*np.pi*340*a)) * np.exp(-a * 45), .6)
a = t(1.5); save("explosion", low(noise(1.5), 14) * np.exp(-a * 3.2) + .5 * np.sin(2*np.pi*(60*a - 12*a*a)) * np.exp(-a * 4))
a = t(.7); save("crash", (low(noise(.7), 5) + .5 * low(noise(.7), 30) * 3) * np.exp(-a * 7))
a = t(.6); save("bomb", np.sin(2*np.pi*(900*a - 480*a*a)) * np.exp(-a * 3) * .4 + low(noise(.6), 6) * np.exp(-a * 20), .5)
a = t(.35); save("zap", np.sign(np.sin(2*np.pi*95*a + 9*np.sin(2*np.pi*31*a))) * noise(.35) * np.exp(-a * 9), .6)
a = t(2.4); save("thunder", low(noise(2.4), 40) * np.exp(-a * 1.8) * (1 + .6*np.sin(2*np.pi*5*a)) + low(noise(2.4), 4) * np.exp(-a * 16) * .5)
a = t(1.3); save("whoosh", low(noise(1.3), 5) * np.sin(np.pi * np.minimum(a / 1.3, 1)) ** .6)
a = t(.5); save("coin", (np.sin(2*np.pi*990*a) * (a < .08) + np.sin(2*np.pi*1320*a) * (a >= .08)) * np.exp(-a * 7), .4)
a = t(.05); save("click", np.sin(2*np.pi*700*a) * np.exp(-a * 90), .4)
a = t(.6); save("chute", low(noise(.6), 9) * np.exp(-((a - .15) ** 2) / .01) + low(noise(.6), 20) * np.exp(-a * 5))
a = t(2.0 + 3000 / R); f = 42
save("engine", loop(sum(np.sin(2*np.pi*f*k*a + k) / k ** .8 for k in range(1, 9)) * (1 + .5*np.sin(2*np.pi*f/2*a)) + low(noise(len(a) / R + 1e-9)[:len(a)], 8) * .6), .6)
save("wind", loop(low(noise(4.0), 10)), .6)
