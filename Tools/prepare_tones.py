"""Run python3 Tools/prepare_tones.py .build/sources with the CC0 HQ MP3s listed in CONTRIBUTING.md."""
from array import array
from pathlib import Path
import math
import subprocess
import sys
import wave

output = Path(__file__).resolve().parents[1] / "Sources/TapLab/Samples"
output.mkdir(exist_ok=True, parents=True)
rate = 48000
# Hand-selected attack pairs in ms. The source recordings are typing sessions:
# treat the second transient as a return and voice the last three as large keys.
pairs = {
    "red": [(73373,73480), (73782,73897), (55771,55880), (29586,29688), (98571,98682), (78650,78774)],
    "brown": [(9371,9510), (2298,2451), (48157,48267), (49723,49820), (52696,52807), (19650,19766)],
    "black": [(13845,13916), (24691,24797), (23598,23671), (24964,25013), (24555,24691), (18187,18304)],
    "silent": [(9239,9371), (5927,6042), (638,765), (2110,2241), (8533,8650), (1065,1185)],
}
# Speed, low-pass cutoff, relative energy, decay time (ms).
profiles = {
    "red": (1.05, 8500, 3.10, 66),
    "brown": (1.00, 11000, 3.35, 92),
    "black": (0.90, 4700, 3.95, 74),
    "silent": (0.96, 2600, 1.80, 33),
    "magnetic": (1.13, 5700, 3.65, 23),
}


def decode(name):
    src = Path(sys.argv[1]) / (name + ".mp3")
    return array("h", subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(src), "-af", "highpass=f=110",
        "-ar", str(rate), "-ac", "1", "-f", "s16le", "-"
    ]))


def render(data, onset, duration, tone, space, up, variant):
    speed, cutoff, energy, decay = profiles[tone]
    if space:
        speed *= 0.82
        energy *= 1.19
    if up:
        energy *= 0.66
    start = (onset - 1) * 48
    length = int(duration * 48 / speed)
    alpha = 1 - math.exp(-math.tau * cutoff / rate)
    filtered = low = 0
    signal = []
    for frame in range(length):
        pos = frame * speed
        i = start + int(pos)
        raw = data[i] + (pos % 1) * (data[i+1] - data[i])
        filtered += alpha * (raw - filtered)
        low += alpha * (filtered - low)
        value = low if tone in ("silent", "black", "magnetic") else filtered
        signal.append(value * math.exp(-frame / (48 * decay)))
    # Add a short, damped housing resonance to space and to the magnetic simulation.
    peak = max(map(abs, signal))
    if space or tone == "magnetic":
        freq = (385 if space else 615) * (1.25 if up else 1) * (1 + .016 * variant)
        weight = .43 if tone == "magnetic" else .19
        for frame in range(length):
            t = frame / rate
            phase = math.tau * freq * t
            body = math.sin(phase) + .49 * math.sin(1.68*phase) + .19 * math.sin(3.06*phase)
            signal[frame] += peak * weight * body * math.exp(-t * (138 if up else 92))
    for i in range(length):
        signal[i] *= min(1, i/16, (length-1-i)/480)
    gain = min(.48 / max(map(abs, signal)), energy / math.sqrt(sum(x*x for x in signal)))
    return array('h', (round(32767 * gain * x) for x in signal))


for tone in profiles:
    source = "red" if tone == "magnetic" else tone
    data = decode(source)
    for index, (down, up) in enumerate(pairs[source]):
        large = index >= 3
        for release in (False, True):
            name = f"{tone}-{'space' if large else 'key'}-{'up' if release else 'down'}-{index%3}"
            pcm = render(data, up if release else down, 56 if release else min(76, up-down-3),
                         tone, large, release, index%3)
            with wave.open(str(output / (name + '.wav')), 'wb') as target:
                target.setparams((1, 2, rate, 0, 'NONE', 'PCM'))
                target.writeframes(pcm.tobytes())
