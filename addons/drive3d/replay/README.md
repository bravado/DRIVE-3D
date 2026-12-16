# D3-11 Replay API (candidate, schema 2)

Standalone, no autoload, track/race dependency or input-map requirement.
The session retains ownership of its clock, actor lifecycle and event dispatch.
Playback is presentation only.

## Two different models

**Physical trajectory replay**: record every committed fixed-tick state and
the actual normalized command sampled for each participant, plus detached
backend diagnostics. Interpolate rigid poses only between consecutive
commits of the same actor and generation. Wheel, gear, RPM, contact, velocity
and other telemetry are the lower committed frame, not resimulated physics.
Reset discontinuities snap. This does not imply deterministic RigidBody3D
resimulation, cross-platform or otherwise. Same-build resimulation is
optional and not implemented.

**Assisted logical replay**: an exact backend/ruleset/configuration/seed
and initial state are required for command reproduction. Drive3DReplayAssistedVerifier.verify reconstructs a fresh tick-zero session
using the real Drive3DAssistedDynamics, shared Drive3DLogicalTraffic and
trusted graph, backend configuration, seed, ruleset and definitions.
Use its track_signature and binding helpers when recording. It compares
all committed frames, normalized commands and events, including logical
payloads. The fixed-roster verifier supports actor-local pause/resume/reset, global
pause/resume and dynamic red gates via explicit ordered host operations.
Call apply_operation at the committed boundary and pass the exact successful
operations to capture for the NEXT committed tick. The initial tick-zero
frame has no operations. Controller transfers, despawn, arbitrary mid-session
snapshots and external checkpoints remain unsupported; start a new session
instead. Hosts must log every operation; snapshots cannot expose all hidden
logical mutations. The original
Archive.verify_assisted callback is a trusted adapter boundary, not
independent evidence of backend reproduction. A trajectory view of assisted
state is not proof of deterministic reproduction.

## API and host composition

- Drive3DReplayController decorates an exclusive Drive3DDriverController.
  Set source and backend_kind before spawning; inject the decorator into
  the clock; bind any input router to the underlying source. Do not give
  that source to another actor. Null source produces neutral. A controller
  is sampled once by the actor; the recorder never samples it. The wrapper
  records normalized analog and discrete fields and strips assisted
  requests and ordered intents for non-assisted actors, as the pinned core does.
- Drive3DReplayRecording.start(session_id, seed, track_signature, bindings,
  metadata={}) validates the fixed roster (1–8 participants) and freezes
  detached signatures. Each binding uses a String actor ID as dictionary
  key and contains actor, controller, drivetrain, backend, ruleset and
  configuration (SHA-256 strings), optional asset_signature (required for
  authored scenes), optional diagnostic Callable. The host owns definition
  immutability and accurate configuration/asset/track hashes. Include
  engine/build-specific rules, track geometry, surface properties and all
  external configuration in those trusted inputs, not merely a display ID.
  Drive3DReplaySignatures.definition(resource, asset_signature) projects
  exported numeric, vector, transform, nested resource and array fields;
  PackedScenes are not opened and need an external dependency fingerprint.
  Signature(value) is for trusted data, never untrusted Resource loading.
- At tick_boundary, after finish and any published gameplay observations,
  call recorder.capture(clock.tick(), batches) exactly once per tick,
  including initial state; drain each actor only once and fan out the
  same typed batches to recorder and gameplay. Capture before next begin.
  A globally paused clock does not create frames. Actor-local pause/fault
  retains old committed tick; command is null if there was no sample.
  Stable roster is required throughout recording; start a new recording
  for actor/controller/configuration changes. Boundary lifecycle changes
  must be reflected in the next capture; reset generation prevents
  interpolation even if an intervening reset pose was not sampled. Do not
  call capture while a tick is pending. First frame has no command.
- stop(), is_recording(), error, frame_count(), document(), compatibility(),
  definitions(). Copies are detached. On a limit/error recording stops
  without appending the offending frame; the prior valid prefix is retained.
- Drive3DReplayArchive.encode(document, expected, definitions) -> String
  (empty on rejection); decode(raw, expected, definitions) and
  validate(document, expected, definitions) -> {ok,document} or {ok,error}.
  expected and definitions are independently built from trusted current
  configuration, not extracted from the imported document. Exact engine
  string/hash, schema, tick rate, track and all participant signatures are
  required. No best-effort fallback. Checksum detects corruption, not
  malicious replacement or competitive authenticity.
- save_local(user://path, raw, expected, definitions) -> Error;
  load_local(...) -> validation result. Single writer; sibling temp,
  flush, rename. Atomic replacement where supported, no fsync/power-loss
  guarantee. Validates before touching existing primary. No arbitrary
  path from imported data, no script or scene instantiation.
- Drive3DReplayPlayer.load_document(document, expected, definitions),
  play/pause/restart, seek(fractional frame index), step(+1/-1),
  set_speed(0.125–8), advance(render_delta), cursor(), frame_count(),
  duration_seconds(), participant_ids(), snapshot(id, interpolate_pose=true),
  capabilities(id), diagnostic(id), events(id). Historical typed events are
  read-only, never dispatched as live signals. Each participant has a
  detached snapshot; call the existing camera.present and telemetry.present
  with those. Clear camera target on explicit seek or stream switch.
- Drive3DReplayGhost.configure(trusted_definition), present(snapshot):
  generated translucent mesh only, no physics object, no actor lease,
  clock reference, occupancy registration, grid placement, forces, live
  checkpoint or score signals. Compose multiple ghosts externally.

## File contract and bounds

Schemas v1/v2 UTF-8 JSON envelope {payload: JSON string, sha256: SHA-256 of
exact payload text}. Inner fields: version, tick_rate, session, seed (decimal
string preserving full nonnegative int64), metadata, compatibility, frames.
Compatibility contains engine, track and keyed participants with vehicle,
handling, drivetrain, backend, ruleset, configuration signatures and [kind,
feature bitmask]. Frames contain global tick, ordered host operations (schema 2 only) and keyed entries: state,
command (or null), diagnostic, events. State carries complete core vehicle
and wheel snapshots with rigid basis axes + origin and SI values. Commands
are [throttle, brake, handbrake, steering, gear_request, assisted_request].
Schema 2 appends an ordered intent-ID array to commands (max 64, IDs 1–9).
Events are [kind, actor, subject, tick, sequence, generation, position,
impulse, previous_surface, surface, from_path, to_path, maneuver, indicator,
indicator_since_tick, offset_s] in schema 2. Nonlogical rows carry empty/default
extensions. Schema 2 serializes fractional numeric values as `~d3f:` followed by 16
lowercase hex characters (eight little-endian IEEE-754 binary64 bytes).
Strings beginning `~d3` are escaped with `~d3s:`. Dictionary keys are not
escaped. Bounded integral values remain JSON numbers. This preserves exact
logical offsets and states across Godot JSON parsing without tolerances.
Host operations are ["reset", actor], ["pause_actor", actor, bool],
["pause_clock", bool] or ["red_gate", from_path, to_path, bool], capped
at 256 per frame, in application order. Physical frames have empty operations.
Schema 1 retains six command fields, ten event fields and kinds
0–11 only. Readers reject mixed versions and unsupported versions; writers
produce schema 2. Legacy trajectories require the same trusted manifest. Actor/event identity remains scoped to
the recording session, not a globally unique string by itself. Event
sequences must increase consecutively after the first observed event.

Limits: 16 MiB serialized envelope, 36,000 frames (up to 10 minutes at
60 Hz, often less due to byte limit), 8 actors, 16 wheels per actor,
256 events per frame, bounded numeric values/counters, 128-character IDs,
64 scalar metadata/diagnostic fields, bounded JSON nesting. Reject unknown
schema, malformed structures, unsupported flags/events, nonfinite values,
signature mismatches and missing commands. No compression or indefinite
recording. Memory overhead and synchronous JSON validation may exceed
serialized size; not yet profiled for mobile/large files.

Generic scalar metadata may hold game mode, run ID, race result ID or
time-trial ID. Race/AI/traffic modules may consume trajectory snapshots
and attach their own validated result envelopes after integration, but
must not use ghost poses to award live points. No #9 dependency. Collision
events use the core typed payload; additive #8 fields need explicit schema
validation/versioning rather than silently accepting unknown payloads.

## Replay Lab and acceptance

    make toolchain
    make test SUITE=tests/replay/test_replay.gd
    make test SUITE=tests/replay/test_replay_lab.gd
    make check
    make run RUN_ARGS=res://demos/replay_lab/main.tscn

1. Record/Stop resets the physical coupe to a known start; drive using
   W/A/S/D or arrows, Space handbrake, Q/E manual shift, 1/2/3 R/N/D.
   Record shifts, braking and reverse. Stop and check run length.
2. Replay freezes the live simulation at a boundary. Observe exact
   speed/gear/RPM/wheel angular velocity/effective pedals. Play/pause,
   restart, scrub, single-step in both directions, change speed and
   cycle all six cameras. No live checkpoint or score effects.
3. Race ghost resets the live vehicle to the recorded initial pose.
   Drive through the cyan noncolliding ghost. The ghost advances from
   the elapsed live tick; after its finish it holds the final pose.
4. Save local, restart the scene, Load local, replay. Export/Import
   opens a text transfer panel; copy the complete JSON into a UTF-8
   file or paste its contents and Import text. Invalid import leaves
   existing run unchanged. Web additionally offers Download JSON.
5. For Web test in a disposable checkout, change run/main_scene in
   project.godot to res://demos/replay_lab/main.tscn and make serve-web.
   Do not commit this change. Test browser download and text import.
   user:// depends on browser IndexedDB/storage availability, origin,
   quota, private browsing and eviction; rename durability may not
   survive reload/power loss. Export a file for durable portability.
   Text transfer is intended for modest recordings, no browser file
   picker or streaming import yet.

The headless regression exercises physical recording and diagnostics.
The hosted Xvfb gate uses the rendered Replay Lab scene, actual UI controls,
and screenshots of recording, playback and the noncolliding ghost.
Owner visual/feel testing and dedicated Web Replay Lab acceptance remain
separate; CI results must be inspected, not assumed.

## Provenance

Reviewed bravado/good-driver at 311123dc078c9e869ae2a4c914f32796288f65a4:
core/persistence/recorded_run.gd, replay_validator.gd, save_store.gd and
docs/persistence.md. Concepts adapted: stable tick/seed/ruleset/catalog
identity, exact reconstructed snapshot verification, bounded data-only
interchange, detached validation and temporary-file replacement. New
implementation; no source copied, no Good Driver dependency or migration
claim. Existing DRIVE-3D procedural car and public camera/telemetry
classes are reused in the demo. No external assets.
