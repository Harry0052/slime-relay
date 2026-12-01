# Slime Relay

**[Play it in your browser](https://harry0052.github.io/slime-relay/)**: on a computer it runs inside a phone frame (use the mouse as a finger); on a phone it opens full screen. No install, nothing to sign up for.


An original physics racing game for phones, built with **Godot 4.7** and
GDScript.

Race a squishy slime through short obstacle courses. Press and hold anywhere
on the course to charge a hop, slide your finger to lean, and let go. A
dotted arc shows where you'll land. Trampolines bounce you high, slides carry
you along, and spikes, gaps and zappers end the run. Finish inside 15 seconds,
and your best run races beside you next time as a see-through ghost, showing
exactly where it was quicker.

There are six courses in three biomes (Candy Meadow, Jelly Caves, Sprinkle
Sky). Each course awards bronze for finishing and silver and gold for quick
times, and medals open six slime looks. Any run can be watched again
alongside your best. Beginner checkpoints are optional: a fall puts you back
at the last flag while the clock keeps running.

Portrait only, and fully offline. There are no accounts, ads, analytics,
purchases or links.

| Slime Relay | Hold and let go | Race your best ghost | Slides and jelly caves | Trampolines and zappers | Gold medals and new looks | Six courses, three biomes | Slime looks |
|---|---|---|---|---|---|---|---|
| ![](store/screenshots/01_slime_relay.png) | ![](store/screenshots/02_hold_and_let_go.png) | ![](store/screenshots/03_race_your_best_ghost.png) | ![](store/screenshots/04_slides_and_jelly_caves.png) | ![](store/screenshots/05_trampolines_and_zappers.png) | ![](store/screenshots/06_gold_medals_and_new_looks.png) | ![](store/screenshots/07_six_courses_three_biomes.png) | ![](store/screenshots/08_slime_looks.png) |

## Status

Release candidate for a first small launch. What that means precisely:

- **Verified here:**
  - Automated tests of the rules:
    - a ghost is nothing but the recorded inputs (press, release and lean, each stamped with its tick), replayed in fixed 1/60 s steps to exactly the same path and time (T01);
    - a replay gives the identical state on every tick at 30, 60 and 120 fps and at jittery frame rates, even after a save round trip (T02);
    - a finish fires once, and is recorded once by its run number (T03);
    - the charge empties on every hop, on a cancelled hold and on retry, and a finger held through a retry must lift first (T04);
    - a press counts on the next tick, and the same real hold gives the same hop, at 30 and at 60 fps (T05);
    - every course has a human-paced reference run, every hop of which still lands if held 1/20 s shorter or longer, and a sloppy player finishes it in time (T06);
    - physics, checkpoints, medals, looks, ghost validation on load, save repair, random input.
  - A content report: every course played 20 times by a sloppy autopilot. It reacts 0.2-0.4 s after landing, holds up to 1/20 s off what it meant, and picks each hop from wherever it really landed. The report checks that every run finishes inside 15 s.
  - An automated play-through with real touches, at four portrait screen sizes, with larger text and on a simulated notched phone. It covers:
    - the first course, guided, hop by hop, to the finish and its medal;
    - racing the ghost;
    - a run that times out, and its replay;
    - the app sent to the background mid-hold;
    - pause, the courses, the closet and the settings.

    On every screen it checks that no text is smaller than 16 px, that all text has enough contrast, that every button is at least 48 px, and that nothing leads outside the game.
  - A 20-minute random-input soak.
  - A debug Android build.

  Numbers and raw evidence are in [docs/TEST_REPORT.md](docs/TEST_REPORT.md).
- **Not verified here:**
  - Play by real people on a physical phone.
  - How the sound actually sounds.

  See [docs/MANUAL_TEST.md](docs/MANUAL_TEST.md).
- **Needs you:** developer accounts, signing keys, a final bundle identifier and the store submission itself. See [docs/EXPORT.md](docs/EXPORT.md).

Known issues are listed, with priorities, in [docs/BUGS.md](docs/BUGS.md).

## How to play

- **Hop.**
  - Press and hold anywhere on the course to charge. The bar under the course fills.
  - Let go to hop: the longer the hold, the higher and further it goes.
  - The clock starts with your first press.
- **Lean.** While holding, slide right for a longer, lower hop, or left for a shorter, higher one. The dotted arc shows where you'll land.
- **Timing.**
  - Let go just before you land and the slime hops the moment it touches down.
  - You can start charging in the air.
  - Low walls can be climbed: hop into one and the slime slides up and over.
- **Tiles.**
  - Trampolines bounce you high (hop as you land on one to go higher).
  - Slides carry you right.
  - Spikes and gaps end the run.
  - Zappers switch on and off on a steady beat (a zig-zag when live, dotted when off).
- **Medals:** bronze for finishing, silver and gold for quick times. The next course opens when you finish one, and medals open new slime looks.
- **Ghost and replays.** Your best run races beside you. After any run, *Watch replay* shows it, rebuilt from its inputs, next to your best.
- **Settings:**
  - music and sound volumes;
  - vibration;
  - reduce motion;
  - larger text;
  - beginner checkpoints;
  - reset progress.

## Run it

1. Install [Godot 4.7.x](https://godotengine.org/download) (standard build).
2. Open `project.godot` in the editor and press Play, or from a terminal:

```bash
godot --path .
```

## Tests

```bash
godot --headless --path . --import
```

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

The second command exits non-zero if any test fails. The automated
play-through needs a display (use `xvfb-run` on a headless box):

```bash
tools/run_bot.sh bot_smoke.gd /tmp/relay-shots 390x844
```

`tools/collect_evidence.sh` runs everything and refreshes `docs/evidence/`.
`tools/make_test_report.py` then rebuilds `docs/TEST_REPORT.md` from it.

## Project layout

```text
main.tscn               boot scene
scenes/                 home, the courses, a race, a replay, the closet
scripts/core/           boot, palette, content loading, the save model
scripts/game/           the course tiles, the slime (fixed-step, input-driven), the careful autopilot, progress and ghosts
scripts/ui/             screens, the course view, and the drawings (courses, slimes, medals)
kit/                    shared foundation: save file, audio, screen flow, clock, widgets, test tools
data/                   tracks.json (six tile courses with reference runs and medal times, looks, biomes, tuning)
assets/                 fonts (OFL), synthesised audio, icons
tests/                  headless tests and play-test bot scenarios
tools/                  content and asset tools (course builder, planner, content report, audio, icons, evidence, report)
docs/                   test report, device test plan, export steps, store listing, bugs
```

`scripts/game/` holds every rule with no nodes. A run is a pure function of
its inputs, so ghosts and replays are just those inputs.

## Making courses

Courses are rows of tiles snapped to a grid (see `scripts/game/track.gd` for
the letters). After a change:

```bash
python3 tools/build_tracks.py
```

```bash
godot --headless --path . --script res://tools/plan_tracks.gd
```

```bash
godot --headless --path . --script res://tools/track_report.gd
```

These rebuild the courses, then store each course's reference run and medal
times, then check that sloppy players can still finish every course in time.
Sound is rendered by `tools/make_audio.py`, and icons by `tools/make_icons.gd`.

## Browser preview

The playable page linked at the top is the game's real web export (Godot,
single-threaded, so it runs on plain static hosting) inside a phone-frame page.
It lives on the `gh-pages` branch and is served by GitHub Pages. To rebuild it:

```bash
tools/make_web_preview.sh /tmp/preview
```

Then commit the contents of that folder to `gh-pages`. Progress in the browser
is saved in the browser's own storage.

## Credits and licences

Game design, courses, code, art and audio in this repository are original to
this project. See [LICENSE.md](LICENSE.md) for terms and third-party notices:
the Godot Engine, and the Fredoka and Lilita One fonts under the SIL Open Font
License. The design brief this was built from is kept as
[GAME_BLUEPRINT.md](GAME_BLUEPRINT.md).
