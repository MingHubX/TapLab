"""Rebuild the bundled single-channel clips from the four CC0 Freesound previews.
Run with python3 Tools/prepare_samples.py path/to/preview-directory (requires ffmpeg).
Inputs key1.mp3 ... key4.mp3 correspond to sounds 421581 ... 421584.
"""
from array import array
from pathlib import Path
import math, subprocess, sys, wave

root = Path(__file__).resolve().parents[1] / 'Sources/TapLab/Samples'
root.mkdir(exist_ok=True, parents=True)
rate = 48000

def decode(number):
    return array('h', subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(Path(sys.argv[1]) / f"key{number}.mp3"),
        "-af", "highpass=f=105", "-ar", str(rate), "-ac", "1", "-f", "s16le", "-"
    ]))

def clip(sound, start_ms, stop_ms, name, speed, level):
    # Trim to just before the first transient, soften both ends and match energy.
    samples = sound[round(start_ms * 48):round(stop_ms * 48)]
    part = []
    for i in range(int((len(samples) - 1) / speed)):
        pos = i * speed
        k = int(pos)
        value = samples[k] + (pos - k) * (samples[k+1] - samples[k])
        part.append(value * min(1, pos / 18, (len(samples) - pos) / 450))
    gain = min(0.49 / max(map(abs, part)), level / math.sqrt(sum(x*x for x in part)))
    pcm = array('h', [round(32767 * gain * x) for x in part])
    with wave.open(str(root / (name + '.wav')), 'wb') as out:
        out.setparams((1, 2, rate, 0, 'NONE', 'PCM'))
        out.writeframes(pcm.tobytes())

for n, (source, down, end, up) in enumerate([(3, 6.9, 93, 126.8), (1, 18, 99, 122.5), (4, 8.7, 98, 125)]):
    sound = decode(source)
    clip(sound, down, end, f'key-down-{n}', 1, 3.3)
    clip(sound, up, 180, f'key-up-{n}', 1, 2.35)
space = decode(2)
for n, speed in enumerate([1, 0.971, 1.026]):
    clip(space, 8, 91, f'space-down-{n}', speed, 4)
    clip(space, 93, 168, f'space-up-{n}', speed, 2.8)
