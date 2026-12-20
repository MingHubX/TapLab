# Audio credits

The creators of the eight Freesound recordings below released them under
[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/).
TapLab uses excerpts from their high-quality MP3 previews for its
[bundled samples](Sources/TapLab/Samples/) and audio demos.

| TapLab tone | Creator | Original recording on Freesound |
| --- | --- | --- |
| Blue | UberBosser | [wKey.wav](https://freesound.org/people/UberBosser/sounds/421581/) |
| Blue | UberBosser | [spacebarKey.wav](https://freesound.org/people/UberBosser/sounds/421582/) |
| Blue | UberBosser | [qKey.wav](https://freesound.org/people/UberBosser/sounds/421583/) |
| Blue | UberBosser | [ctrlKey.wav](https://freesound.org/people/UberBosser/sounds/421584/) |
| Red and simulated magnetic | handygaber | [Keyboard clicking typing Cherry Red Mechanical](https://freesound.org/people/handygaber/sounds/499773/) |
| Brown | majod | [Mechanical Keyboard Cherry MX Brown](https://freesound.org/people/majod/sounds/400167/) |
| Black | ujonathan | [leopold fc980m pd cherry mx black.flac](https://freesound.org/people/ujonathan/sounds/628325/) |
| Silent | bonesawmgraw | [Typing Slow_A01.wav](https://freesound.org/people/bonesawmgraw/sounds/572977/) |

[prepare_samples.py](Tools/prepare_samples.py) separates the Blue presses and
releases and resamples the spacebar recording at three speeds.
[prepare_tones.py](Tools/prepare_tones.py) selects pairs of transients from the
other recordings to represent presses and releases. It lowers the pitch of
selected strikes for the spacebar and adds resonance. The magnetic simulation
uses the Red recording with a shorter decay and synthesized resonance.

Both scripts filter the clips, apply fades, adjust levels and export mono
16-bit PCM WAV files at 48 kHz.
