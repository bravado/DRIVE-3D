# D3-09 racing API (candidate)

Foundation: 71109c36cd463bf9102da5805a675a19fd48e6f3. Addon-only
racing classes use existing track and vehicle contracts. No new tick owner,
autoload, global input bindings, physics, camera, AI, replay or persistence.

## Composition

- Drive3DRaceDefinition (Resource): race_id, track, stages, grid_spawn_ids,
  lap_count, countdown_ticks (60 Hz), initial_time_seconds (0 disables
  deadlines), time_trial (one participant), validation_errors(), checkpoint(id),
  grid_pose(index, root=identity). Treat the configuration as immutable for
  its lifetime, including across attempts sharing personal bests.
- Drive3DRaceStage (Resource): checkpoint_ids (one or more explicitly
  equivalent gates), extension_seconds (nonnegative).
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
progress, earlier last accepted crossing, lower grid index. No speculative
between-gate progress; exact ties use grid order. Race event sequence
is in grid iteration order then within-actor crossing order, not a global
fraction ordering; classification uses timestamps independent of dispatch.
No cross-platform physical determinism claim.

## Demo and validation

    make toolchain
    make test SUITE=tests/racing/test_checkpoint_sweep.gd
    make test SUITE=tests/racing/test_race_session.gd
    make test SUITE=tests/racing/test_arcade_trial.gd
    make check
    make smoke-native
    make smoke-web
    make run RUN_ARGS="res://demos/racing_lab/main.tscn"

Original procedural low-poly eight-checkpoint ring uses provisional merged
chassis and keyboard adapter, plus a scripted non-colliding mock pace car
(no AI). Inspect starting grid, countdown, WASD steering/throttle/brake,
space handbrake, checkpoint order, lap/sector timers, rank, two-lap finish,
P pause, R restart. Drive counterclockwise in map view, follow gold checkpoints,
white start/finish. Mock pace car follows a fixed circle, not traffic or
racing AI. Both cars share the host clock. For Web-specific graphical
validation use a disposable checkout with the racing scene as main scene,
as described for Driving Lab. Existing smoke exports still boot bootstrap.

## Known limits / acceptance

This candidate is not executed locally: no Godot or direct GitHub DNS in
the authoring environment. Hosted CI and owner visual playtest required.
Checkpoint ordering prevents skipped-gate shortcuts, not arbitrary
off-track travel between legal gates. Course authors must place sufficient
mandatory stages and physical barriers or add a separate corridor policy.
There is no automatic route adherence test or continuous ranking along
splines. Alternative gates are equivalent per stage, not persistent branch
locks; more complex route-specific rules need explicit additional stages
or a later extension. Wrong-way is detected at reverse gate crossings,
not continuously between gates. Pose sweep is a chord approximation,
not a curved swept-volume collision test. In-memory personal bests only.
Demo is authored here using the original merged Driving Lab car visuals;
no third-party art or independent publication.
