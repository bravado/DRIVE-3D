# D3-09 racing API (candidate)

Foundation: f6a6456a584d1d5fbf66ddbec9e34de08b9a25f1 (merged production drivetrain). Addon-only
racing classes use existing track and vehicle contracts. No new tick owner,
autoload, global input bindings, physics, camera, AI, replay or persistence.

## Composition

- Drive3DRaceDefinition (Resource): race_id, track, stages, grid_spawn_ids,
  lap_count, countdown_ticks (60 Hz), initial_time_seconds (0 disables
  deadlines), time_trial (one participant), validation_errors(), checkpoint(id),
  grid_pose(index, root=identity). Treat the configuration as immutable for
  its lifetime, including across attempts sharing personal bests.
- Drive3DRaceStage (Resource): checkpoint_ids (one or more explicitly
  equivalent gates), extension_seconds (nonnegative), optional progress_line_id,
  progress_half_width_m and progress_half_height_m (positive corridor dimensions).
- Drive3DCheckpointSweep.intersect(frame,width_m,height_m,from,to) -> Dictionary:
  empty for no hit; otherwise direction (+1 forward/-1 reverse), fraction
  (0..1), position_m. Point is chassis origin, not wheel or bumper.
- Drive3DRaceSession (RefCounted): prepare(clock,config,ids,root=identity),
  start(), observe(), pause(), resume(), reset() -> bool. phase(),
  countdown_remaining_ticks(), elapsed_seconds(), classification(),
  personal_best_seconds(id), drain_events().
- Drive3DRaceEvent: typed Kind, tick, sequence, run, actor_id, checkpoint_id,
  elapsed_seconds, value_seconds, lap, reason. Event sequence is monotonic
  within a session, run increments at prepare. Drain once then fan out;
  do not separately publish the same checkpoint from another adapter.

Host supplies the same clock used by vehicles. Spawn each ID in ordered grid
slots (within 0.5 m), pause the actors for countdown, then prepare/start.
Call observe once after every finish_tick even when the step reports failure;
for the physical host connect to tick_boundary. At STARTED (phase RUNNING),
resume entrants before the next begin_tick. With zero countdown resume
immediately. Race code does not apply controls or motion. A moving entrant
during countdown is retired (1 mm origin tolerance from its starting pose).
Host drains vehicle events independently. Race session publishes only
accepted checkpoint observations through clock.publish_checkpoint.

Race pause/resume explicitly owns delegated global pause while active;
host must not independently change pause during this operation. Per-actor
pause is independent and race time continues. Call reset at a boundary
before repositioning actors with clock.reset and preparing again. A vehicle
reset mid-run, fault, despawn or skipped committed observation retires
that entrant instead of sweeping an unobserved teleport. Repeated boundary
calls are idempotent; same-tick reset/despawn can still be observed.
Finished rows are frozen; host may freeze finished actors. Race finishes
when all entrants have finished or retired.

## Gates, progress and clocks

Stage 0 is a unique directional start/finish gate. At green, total timing
starts; first valid start crossing begins lap 1 and sector 1. Every other
stage must be crossed in sequence, then stage 0 completes the lap. A stage
can accept one of multiple alternative branch gates; all alternatives
have the same rank and extension. Define subsequent required stages where
branches rejoin. No implicit routing by proximity. Assisted graph IDs,
when both endpoint IDs are known, must match a path-tagged gate at one
endpoint. Physical vehicles have no graph position capability.

Sweep transforms both committed origins into each gate's full rigid world
frame (root * checkpoint.frame). Local -Z is forward. X/Y must lie within
half width/height. Arrival on plane counts once, departure does not.
Hits are sorted by fraction then checkpoint ID, distinct accepted fractions
must strictly increase. Reverse hits set wrong_way; accepted forward hits
clear it. Wrong order/reverse hits cannot award stages or time. Clock
publication must succeed before race progress changes. Multiple distinct
valid gates per tick are accepted. Timestamp uses fixed tick time plus
linear segment fraction, not render time. Arcade deadline is per entrant
from green, checked at crossing time before granting extension. No
extension on final finish. PB is best green-to-finish total for the same
actor and configuration instance in time trial; -1 means none. No disk I/O.

Classification returns detached dictionaries in rank order:
actor_id, position (1-based), grid (0-based), progress (accepted crossings,
including initial start), next (stage index), started, laps (completed),
last_cross, lap_start, sector_start, last_sector, last_lap, best_lap,
lap_times, sector_times, wrong_way, deadline, finish, retired, reason,
retired_at, generation, total_seconds, current_lap_seconds,
current_sector_seconds, remaining_seconds (-1 if disabled). Negative
finish/last/best indicates unavailable. Times are seconds. Finished
first by exact finish time, active before retired, then higher confirmed
progress, earlier last accepted crossing, lower grid index. For equal confirmed progress, optional sector_fraction ranks entrants first,
then earlier last crossing and grid order. Without reliable metadata the fraction
is zero. Ordered gate count always dominates the fraction. Race event sequence
is in grid iteration order then within-actor crossing order, not a global
fraction ordering; classification uses timestamps independent of dispatch.
No cross-platform physical determinism claim.

## Optional sector progress

A stage may name a Drive3DRacingLine running from its preceding unique gate to
its unique destination gate (including the closing sector back to start).
Both endpoints must match gate origins to within 0.5 m and forward axes must
agree. Lines are track-local, transformed into the same rigid world frame as
checkpoints. Branch stages intentionally use checkpoint-only ranking unless
unambiguous sector metadata is authored.

The session projects consecutive committed origins onto the sector's sampled
3D polyline, using a local-frame width and height corridor. Ambiguous projections,
wrong-order or reverse gate crossings, discontinuous projected distance,
out-of-corridor travel or inconsistent known path IDs invalidate fractional
ranking for the rest of that sector. A following valid ordered gate reinitializes
it. Backward travel reduces fraction and emits a sector-reverse wrong-way event;
forward recovery can clear it. Reset, fault or skipped observations retire the
entrant and discard speculative progress. There is no projection-based lap
completion, checkpoint extension, or time award. Fraction is below one until
a gate is actually accepted. Projection is a point/chord approximation and
can be conservative near ambiguous corners.

This is not a general anti-shortcut detector: a driver could take a shorter
path within a valid corridor, or leave the corridor and later reach the next
mandatory gate. Sub-tick departures/re-entries can be missed. Use sufficient
mandatory checkpoints, bounded corridor authoring and physical course barriers;
a separate route adherence/collision policy may be added by a game. Overpasses
separated by more than corridor height do not earn fractional ranking. Closely
spaced decks need narrower authored corridors or explicit path metadata.

## Racing Lab

The physical coupe uses the merged D3-05 drivetrain, tire model, engine braking,
reverse gear, and assists. No library physics or input contracts are changed.
Arcade and Stunt handling selections are independent of Auto transmission.
Changes to race mode, profile and transmission are applied on Restart; a
profile/transmission change acquires a fresh physical actor and forfeits its
old per-actor PB. PB is in memory and remains across identical time-trial
restarts; changing mode/configuration or closing the game clears it.

The authored ring radius is 48 m, road width 16 m, 96 visual segments with
continuous collision barriers, 8 mandatory directional gates, authored
16-chord sector lines and a 3-second stationary countdown. Arcade mode uses
two laps, a 45 s initial deadline and 8 s per accepted nonfinal gate.
Time trial uses one lap without deadline. The second entrant in Arcade is a
noncolliding scripted pace car, explicitly not production racing AI.
Circuit dimensions and grip/assist values are candidate tuning, not measured
handling results. The visual grass and road share a flat collision surface.
The camera uses shared committed car interpolation, yaw-only chase heading,
and the accepted Driving Lab driver-eye offset/cabin visibility in cockpit.

### Controls

- Keyboard: WASD or arrows, Space handbrake, Q/E down/up, 1/2/3 reverse,
  neutral/drive; P pause, R restart, C chase/cockpit.
- Gamepad: select Gamepad; left stick, right/left trigger throttle/brake,
  A handbrake, shoulders shift, X/Y/B reverse/neutral/drive. Device 0 by default.
- Mobile: select Touch; hold independent steering and throttle regions,
  gear row R/N/D/−/+; use dashboard Restart, Pause and camera buttons.
- Brake-to-reverse is left off in Racing Lab; explicit reverse requests use
  the merged direction guards. Driving Lab continues to expose that option.

### Native and Web playtest

```sh
git checkout d3-09-racing
make toolchain
make check
make test SUITE=tests/racing/test_checkpoint_sweep.gd
make test SUITE=tests/racing/test_race_session.gd
make test SUITE=tests/racing/test_arcade_trial.gd
make test SUITE=tests/racing/test_sector_progress.gd
make run RUN_ARGS="res://demos/racing_lab/main.tscn"
```

Hold throttle during countdown: neither entrant should move. Release and
reapply at green. Drive counterclockwise following white start and gold gates,
brake before corners as necessary; verify the next checkpoint, rank, timed
extensions, and lap count. Turn around through a gate and confirm no award.
Compare manual/automatic in both handling profiles; pause, restart while
paused, and finish both modes. Verify results, PB retention on an unchanged
trial, and cockpit eye attachment. Test source changes and independent touch
fingers, including after focus loss.

For Web, use a disposable checkout and change the main scene only locally:

```sh
sed -i 's|res://demos/bootstrap/main.tscn|res://demos/racing_lab/main.tscn|' project.godot
make serve-web
# Visit the printed loopback URL, click canvas, repeat the same tests.
# Restore project.godot before committing; actual mobile needs authorized HTTPS.
```

Stock make smoke-native and make smoke-web still boot the original bootstrap.
Racing Lab Web input/rendering must be separately played; the native graphical
CI test is not a Web-specific test.

### Graphical CI acceptance

```sh
python3 tools/run_checked.py --log build/logs/racing-graphics.log --marker DRIVE3D_RACING_GRAPHICS_OK --timeout 240 -- xvfb-run -a -s '-screen 0 1600x1000x24' .toolchain/bin/godot --audio-driver Dummy --fixed-fps 60 --path . --script res://tools/capture_racing.gd
```

The additive CI step renders the actual scene using software GL, verifies
multiple visible scene colors outside the dashboard, frozen countdown, actual
keyboard throttle and gear requests, timer extension, cockpit attachment,
pause, restart, independent handling/transmission choices, multitouch and
a complete physical time-trial lap using real gamepad adapter events from a
test-only pursuit controller. It asserts nine ordered crossings, one completed
lap, a positive finish time and matching PB, tracks peak speed and radial
error, and verifies restart clears progress while retaining PB. No chassis
teleport, mock player, synthetic checkpoint publication, or production AI.
Artifacts: racing-countdown, first-checkpoint, cockpit, paused,
mobile-controls, mobile-portrait, mid-lap, results and restart PNGs under
build/evidence/; build/logs/racing-graphics.log contains D3-09 MEASURE and
graphical markers. Hosted output is required before claiming a measured lap
or successful screenshots; the authoring runtime has no Godot binary or
direct GitHub DNS.

## Remaining limitations

Ordered checkpoints do not prove continuous route adherence; see sector
progress above. Alternative gates are equivalent per stage, not persistent
branch locks. Wrong-way detection outside valid progress metadata remains
reverse-gate based. In-memory PB only, no ghost/replay persistence.
Scripted pace participant is noncolliding and does not adapt to traffic.
No production racing AI (issue #10), no cross-platform determinism claim.
The original procedural car and circuit are project-authored.
