"""Renders every sound in assets/audio for Slime Relay.

All audio is synthesised from scratch by tools/audiokit.py (no samples, no
third-party recordings, no voices), so it is original and reproducible:

    python3 tools/make_audio.py          # needs numpy, scipy, soundfile

Sound effects are 16-bit mono WAV; the music loop is stereo Ogg Vorbis. The
four layers: tap (interface, the hop, the charge, a landing), success (a
trampoline boing, a checkpoint, the finish), failure (a soft splat, a buzzer
for time) and ambience (a bouncy candy loop for menus and a quicker one for
races).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np

import audiokit as ak

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
KEY = 60  # C4
fx = ak.SFX(key=KEY, voice="marimba", scale="major")
chip = ak.SFX(key=KEY + 12, voice="chip", scale="major")
hi = ak.SFX(key=KEY + 12, voice="kalimba", scale="major")
low = ak.SFX(key=KEY - 12, voice="pluck", scale="major")
bell = ak.SFX(key=KEY + 12, voice="bell", scale="major")
squeak = ak.SFX(key=KEY + 12, voice="kalimba", scale="major")

SOUNDS = {
    "tap": (low.tap(), dict(loud_db=-24)),
    "back": (low.back(), dict(loud_db=-24)),
    "toggle_on": (low.toggle(True), dict(loud_db=-24, max_len=0.25)),
    "toggle_off": (low.toggle(False), dict(loud_db=-24, max_len=0.25)),
    "charge": (squeak.squish(), dict(loud_db=-28, max_len=0.25)),
    "hop": (hi.jump(), dict(loud_db=-22, max_len=0.35)),
    "land": (low.land(), dict(loud_db=-26, max_len=0.25)),
    "boing": (chip.boing(), dict(loud_db=-22, max_len=0.45)),
    "flag": (hi.pickup(4), dict(loud_db=-22, max_len=0.3, verb=0.15)),
    "splat": (fx.squish(), dict(loud_db=-22, max_len=0.5)),
    "buzz": (low.error(), dict(loud_db=-24, max_len=0.6)),
    "retry": (hi.pickup(1), dict(loud_db=-26, max_len=0.25)),
    "pop": (hi.pop(2), dict(loud_db=-24, max_len=0.25)),
    "finish": (bell.win(), dict(loud_db=-20, verb=0.35)),
}

THEME = dict(
    bpm=104, root=53, mode="major", bars=16, seed=3030, prog=[0, 4, 5, 3, 0, 4, 3, 4],
    reverb=dict(decay=0.8, bright=0.6, wet_db=-16), peak_db=-7.0,
    tracks=[
        dict(type="pad", gain=-32, send=0.3, kw=dict(cutoff=1500.0)),
        dict(type="bass", pattern="bounce", gain=-18),
        dict(type="arp", inst="marimba", pattern="sparse", gain=-24, oct=1, send=0.2),
        dict(type="melody", inst="kalimba", style="sing", gain=-20, oct=1, send=0.25),
        dict(type="drums", pattern="half", gain=-34),
    ],
)

RACE = dict(
    bpm=128, root=55, mode="mixolydian", bars=16, seed=3131, prog=[0, 6, 3, 4, 0, 6, 3, 4],
    reverb=dict(decay=0.6, bright=0.6, wet_db=-18), peak_db=-7.0,
    tracks=[
        dict(type="bass", pattern="bounce", gain=-17),
        dict(type="arp", inst="xylo", pattern="sparse", gain=-24, oct=1, send=0.15),
        dict(type="melody", inst="chip", style="sing", gain=-24, oct=1, send=0.15),
        dict(type="drums", pattern="half", gain=-30),
    ],
)


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, (raw, opts) in SOUNDS.items():
        x = ak.finish_sfx(raw, **opts)
        assert np.isfinite(x).all() and len(x) > 200, name
        ak.save_wav(os.path.join(OUT, name + ".wav"), x)
        st = ak.stats(x)
        print(f"{name:16s} {st['sec']:5.2f} {st['peak_db']:7.1f} {st['rms_db']:7.1f}")
    for name, spec in (("theme", THEME), ("race", RACE)):
        song = ak.Song(spec).render()
        assert np.isfinite(song).all()
        ak.save_ogg(os.path.join(OUT, name + ".ogg"), song)
        print(name, ak.stats(song))


if __name__ == "__main__":
    main()
