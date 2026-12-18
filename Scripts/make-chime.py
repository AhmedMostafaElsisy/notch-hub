"""Writes NotchHub's built-in countdown chime (an original sound, made from sine waves).

Usage: python3 -I Scripts/make-chime.py out.wav
Nine soft ticks, one per second, then a rising three-note bell that ends at 10 s,
so the chime finishes exactly when the call starts.
"""
import math
import struct
import sys
import wave

RATE = 44100
LENGTH = 10.0


def tone(buf: list[float], start: float, freq: float, dur: float, vol: float, decay: float) -> None:
    first = int(start * RATE)
    for i in range(int(dur * RATE)):
        t = i / RATE
        env = math.exp(-t * decay) * min(1.0, t * 400)  # quick attack, exponential fade
        sample = math.sin(2 * math.pi * freq * t) + 0.3 * math.sin(2 * math.pi * freq * 2 * t)
        j = first + i
        if j < len(buf):
            buf[j] += vol * env * sample


def main(out: str) -> None:
    buf = [0.0] * int(LENGTH * RATE)
    for second in range(9):
        tone(buf, second, 1046.5 if second < 6 else 1318.5, 0.12, 0.18 + second * 0.02, 30)
    # C6, E6, G6, then a held C7 bell that fades out by 10 s.
    for k, freq in enumerate([1046.5, 1318.5, 1568.0]):
        tone(buf, 9.0 + k * 0.12, freq, 0.6, 0.30, 6)
    tone(buf, 9.36, 2093.0, 0.64, 0.28, 5)
    peak = max(abs(s) for s in buf) or 1.0
    with wave.open(out, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(s / peak * 0.8 * 32767)) for s in buf))


if __name__ == "__main__":
    main(sys.argv[1])
