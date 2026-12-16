# D3-11 Replay API (candidate, schema 1)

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
and initial state are required for command reproduction. Archive.verify_assisted
is a trusted detached adapter boundary: it passes only the initial frame,
seed, exact manifest and command stream to a caller-supplied reproducer and
compares the complete returned frames. It does not load or select a backend
from replay data. The actual production assisted implementation, ordered
intents, logical event extensions and lifecycle-command recording remain
integration work with #14. Schema 1 only supports the existing legacy
assisted_request enum and core typed events. Do not advertise verified
assisted reproduction until that integration and its regression tests pass.
A trajectory view of assisted state is not proof of deterministic reproduction.

## API and host composition

- Drive3DReplayController decorates an exclusive Drive3DDriverController.
  Set source and backend_kind before spawning; inject the decorator into
  the clock; bind any input router to the underlying source. Do not give
  that source to another actor. Null source produces neutral. A controller
  is sampled once by the actor; the recorder never samples it. The wrapper
  records normalized analog and discrete fields and strips assisted
  requests for non-assisted actors, as the pinned core does.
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

Schema v1 UTF-8 JSON envelope {payload: JSON string, sha256: SHA-256 of
exact payload text}. Inner fields: version, tick_rate, session, seed (decimal
string preserving full nonnegative int64), metadata, compatibility, frames.
Compatibility contains engine, track and keyed participants with vehicle,
handling, drivetrain, backend, ruleset, configuration signatures and [kind,
feature bitmask]. Frames contain global tick and keyed entries: state,
command (or null), diagnostic, events. State carries complete core vehicle
and wheel snapshots with rigid basis axes + origin and SI values. Commands
are [throttle, brake, handbrake, steering, gear_request, assisted_request].
Events are [kind, actor, subject, tick, sequence, generation, position,
impulse, previous_surface, surface]. Actor/event identity remains scoped to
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

Graphical test exercises actual physical recording and diagnostics,
playback clock isolation, camera/telemetry and ghost challenge scene
readiness headlessly. Owner visual/feel testing and native/Web graphical
acceptance remain required. No Godot executable/direct network in the
authoring runtime; hosted CI and owner acceptance must be inspected,
not assumed. No master/demo/CI modifications.

## Provenance

Reviewed bravado/good-driver at 311123dc078c9e869ae2a4c914f32796288f65a4:
core/persistence/recorded_run.gd, replay_validator.gd, save_store.gd and
docs/persistence.md. Concepts adapted: stable tick/seed/ruleset/catalog
identity, exact reconstructed snapshot verification, bounded data-only
interchange, detached validation and temporary-file replacement. New
implementation; no source copied, no Good Driver dependency or migration
claim. Existing DRIVE-3D procedural car and public camera/telemetry
classes are reused in the demo. No external assets.
