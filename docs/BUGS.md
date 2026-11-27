# Known issues and open risks

Priorities: **P0** blocks release, **P1** should be resolved before a public
launch, **P2** is polish. Nothing here is hidden behind a passing test.

## P0

None known.

## P1

| # | Issue | Why it matters | What to do |
|---|---|---|---|
| 1 | Never played by a person on a phone. | The blueprint's top risk is sloppy jump precision. The courses are checked by a sloppy autopilot (late reactions, holds up to 1/20 s off), but that is a model of a thumb, not a thumb. | Run `docs/MANUAL_TEST.md`; tune `charge_ticks`, the lean and the course spacing in `data/tracks.json`. |
| 2 | The 15-second limit is tight for beginners on later courses. | Sloppy autopilot runs take up to about 14 s on Relay Finale and Zap Tunnel. Beginner checkpoints help with falls but not with time. | Watch new players; lengthen `limit` per course in `data/tracks.json` if needed (the report checks it). |
| 3 | Six courses, not the blueprint's long-term twelve, and no course editor. | The release set (blueprint: 6 tracks) is met. The editor is post-MVP by the blueprint's own rule ("only after ghost replay stable"). | Add courses with `tools/build_tracks.py`; the editor is a next milestone. |
| 4 | Audio has not been listened to by a person. | All sounds and the music are synthesised by code and checked only numerically. | Listen on a phone speaker and headphones; tune `tools/make_audio.py`. |
| 5 | Bundle identifier is a placeholder (`com.harry0052.slimerelay`). | It cannot be changed after the first store upload. | Decide the final id before uploading. |
| 6 | Only a debug-signed APK was built. | Store builds need a release keystore, and iOS needs a Mac with Xcode. | Follow `docs/EXPORT.md`. |

## P2

| # | Issue | Notes |
|---|---|---|
| 7 | Ghosts are kept for the course data they were recorded on. | A ghost that no longer replays to its stored time (an edited save, or a course changed in an update) is dropped on load. Its medal stays. |
| 8 | There is no on-screen debug overlay for state transitions (blueprint G0). | Transitions are logged (`App.state_log`) and checked by the flow test instead. |
| 9 | "Larger text" applies from the next screen, not instantly. | A toast says so. |
| 10 | The aim arc shows where a hop lands if let go now. | It makes precise hops learnable, by design. It isn't shown in mid-air. |
| 11 | English only. | All text is in `data/tracks.json` or the screen scripts. |

## Fixed during the build

- The first fixed reference routes only worked with frame-perfect holds. The play-test bot, holding a tick or two late, landed on spikes. Courses are now checked hop by hop from wherever the slime really lands, with every hold up to 3 ticks off.
- A slime could land in a gap between a trampoline and a wall too tall to hop, with no way out; the trampolines now sit flush against those walls.
- The course view had no size inside its touch area (a plain container), so nothing drew; the touch area is now a proper layout container.
