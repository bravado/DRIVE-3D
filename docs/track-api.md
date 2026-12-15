# D3-07 — Track public API (schema 1)

Independent addon module: `addons/drive3d/tracks/` plus `world/surface_definition.gd`. All globally registered public classes are prefixed Drive3D. Uses only the shared `Drive3DContract` validation helper; no mandatory autoload, input map, vehicle dependency or physics tick ownership. Definitions are authored resources; consumers must treat them as immutable after validation/build. Sampling returns fresh frame resources, not mutable simulation state.

## Coordinates and units

Godot right-handed coordinates in SI metres. +Y is world up only for ordinary level scenes. Every track frame is a rigid Transform3D: basis.x = right, basis.y = local surface normal, -basis.z = forward. No scaling, reflection, shear or nonfinite values. Inverted normals are valid. Track-root local coordinates are the common space; piece strip and socket frames are piece-local and transformed by piece.placement. Consumers convert to world using the track root global_transform (including basis rotation for normals). Keep root transforms rigid. A frame is a travel pose, not an outward-facing port.

## Physical layer

| Type | Public fields / methods |
|---|---|
| Drive3DTrackFrame | pose: Transform3D; static valid_pose(value), continuous(a,b), from_forward_normal(point,forward,normal). Last method requires finite nonparallel nonzero vectors. |
| Drive3DSampledSpline | frames: Array[Transform3D]; valid(), length_m(), sample(distance_m) -> Drive3DTrackFrame or null. Piecewise linear positions, cumulative chord length, quaternion interpolation of full orientation. |
| Drive3DTrackStrip | spline, width_m, surface_id; valid(), edge(index,side) (side ±1), build_mesh() -> ArrayMesh or null. |
| Drive3DTrackSocket | id, frame, width_m, is_entry; valid(); static placement(exit_world,entry_local) -> Transform3D. Both entry and exit face travel direction. |
| Drive3DTrackPiece | id, placement, strips, imported_scene, imported_surface_id, sockets; socket(id), valid(). |
| Drive3DSocketLink | from_piece/from_socket/to_piece/to_socket; valid(a,b). Explicit physical seam, never a graph edge. |
| Drive3DTrackBuilder | collision_layer (default 1), collision_mask (default 0); build(definition) -> detached Node3D or null; static surface_id(collider) -> StringName. |

Spline samples must have nonzero separation and forward tangents agreeing with each adjacent chord; positions outside range clamp, nonfinite queries return null. Sample density and interpolation are authored, not a hidden global-up Frenet frame. Supply sufficiently dense samples for curves and banking transitions; use explicit normals through vertical/inverted sections. Each procedural strip generates two edge vertices per sample, indexed triangles and local-normal vertex normals; StaticBody3D uses matching concave mesh collision. Front faces follow the authored local normal. Rigid frames share `Drive3DContract.valid_pose` with vehicle state. Socket validation separately checks position tolerance 1 mm, each axis dot >= .999, width tolerance 1 mm and physical socket-edge tolerance 1 mm. Each physical socket may be connected once. Open sockets and disconnected pieces are legal. Joins do not automatically generate graph links. Road intersections can contain multiple physical ribbons; mesh union/welding is not implemented.

### Surface handoff (D3-02/D3-08)

`Drive3DSurfaceDefinition` (world/surface_definition.gd): id: StringName (nonempty, no edge whitespace), grip_multiplier: float (dimensionless, >=0), rolling_resistance: float (dimensionless, >=0), effects_tags: Array[StringName], valid(). Surface IDs are explicit and stable; each generated body carries `drive3d_surface_id` metadata and the track definition resolves that ID. `Drive3DTrackBuilder.surface_id(collider)` returns empty for absent, wrong-type or syntactically invalid metadata (it does not resolve unknown but well-formed IDs without a definition). The vehicle contract needs only WheelState.surface_id and world-space contact point/normal; no dependency on this track module. Never substitute graph surface hints for actual contact data. Collision layer numbers are configurable until D3-08 integration freezes shared conventions. No tire force/grip computation here.

### Imported environments

Wrap a trusted imported GLB PackedScene with authored static collision (or use a GLB with explicitly imported static collision). Assign the wrapper to TrackPiece.imported_scene, set its imported_surface_id, author sockets and placement in the same local frame. Each StaticBody3D may specify drive3d_surface_id as an explicit override; invalid IDs or dynamic CollisionObject3D nodes reject build. Geometry-only GLBs are allowed; the builder never guesses collision, lane connectivity, checkpoints or surface IDs from mesh names. The importer is not an untrusted scene/script sandbox. Example: assets/track_pieces/imported_pad.glb and imported_pad.tscn, used by the geometry regression. Author navigation and gameplay separately.

## Navigation layer

| Type | Public fields / methods |
|---|---|
| Drive3DTrackPath | id, spline (track-local), width_m, optional surface_id hint, airborne (default false); valid(). |
| Drive3DNavigationLink | from_id, to_id, maneuver (StringName, default straight). |
| Drive3DTrackGraph | paths, links; path(id), length_m(id), sample(id,distance_m), successors(id), maneuver(from_id,to_id), route(start,goal,allow_airborne=false), validate(). |

Explicit directed path adjacency, full endpoint orientation continuity, no reverse links or proximity links. Paths are separate from strip geometry and may share X/Z with distinct elevation, or even intersect geometrically without adjacency. A route includes both endpoints, minimizes number of path transitions, and breaks ties by sorted stable path IDs. Cycles, branches and terminal paths are supported; missing/unreachable returns empty. Airborne paths are opt-in to routing and have no inherent physical geometry. Author takeoff/landing frames and a virtual gap path; vehicle simulation alone decides whether a jump succeeds. AI should not infer legal connectivity from geometric intersection or consider a jump automatically feasible. Assisted backends own path-distance traversal, overshoot, maneuver selection and state; track graph is not a controller.

## Gameplay layer

| Type | Public fields / methods |
|---|---|
| Drive3DTrackCheckpoint | id, frame, width_m, height_m, optional path_id; valid(). Frame origin is center of a directional rectangular plane; -Z is crossing direction. |
| Drive3DTrackSpawn | id, frame, optional path_id; valid(). Spawn pose is authored, not actor reset authority. |
| Drive3DRacingLine | id, spline, optional path_id; valid(). Ideal sampled path, never required to match a graph path or car motion. |
| Drive3DTrackDefinition | id, schema_version=1, surfaces, pieces, seams, optional graph, checkpoints, spawns, racing_lines; piece(id), surface(id), validate() -> PackedStringArray of diagnostics. |

Checkpoint array order is authored metadata, not a lap system. D3-09 owns directional swept crossing, ordered laps and idempotent event handling; D3-10 owns racing-line selection and AI command generation. D3-13 owns allowlisted data-only versioned interchange and editing; Godot ResourceSaver .tres round trip is supported for trusted authoring only, not an untrusted interchange contract. IDs and navigation maneuver/effects tags use `Drive3DContract.valid_id`: nonempty StringName values with no leading/trailing whitespace (no silent trimming). Empty is allowed for optional path/surface hints and imported surface only when no imported scene is supplied; piece/path/surface IDs are unique in their respective namespaces, socket IDs within a piece, gameplay IDs unique across checkpoint/spawn/racing line collections. IDs are not derived from array positions, node paths or mesh names. Persist those IDs and schema version. Validate entire definition before building or consuming; no runtime graph mutation or dynamic geometry updates. Geometry may exist without graph or gameplay, and a graph may exist without physical pieces.

See [combined integration contract](integration-api.md) for the vehicle handoff and acceptance gates.

## Example

```gdscript
var track: Drive3DTrackDefinition = load("res://my_track.tres")
var builder := Drive3DTrackBuilder.new()
var geometry: Node3D = builder.build(track)
builder.free()
if geometry != null:
    add_child(geometry)
    if track.graph != null:
        var route: Array[StringName] = track.graph.route(&"start", &"finish")
```

## Manual and automated validation

```sh
make toolchain
make test SUITE=tests/tracks/test_track_contract.gd
make test SUITE=tests/tracks/test_track_geometry.gd
make test SUITE=tests/tracks/test_track_demo.gd
make check
make run RUN_ARGS="res://demos/track_lab/main.tscn"
make smoke-native
make smoke-web
```

Track Lab is an independent scene, not the bootstrap main scene. Space cycles overview, overpass/jump and inverted underside views. Cyan paths, magenta airborne guide, orange sockets, yellow checkpoint; red/right, green/normal, blue/forward axes. Inspect straight/curve/S-bend/hairpin/hill continuity, crossing levels and jump gap; the inverted strip should be visible from beneath. Tests cover a four-quarter closed circuit, branching, no implicit reverse or overpass connection, explicit airborne route, geometry edge seams, orientation, invalid resources, stable .tres IDs, GLB metadata, physics ray queries and scene readiness. Bootstrap CI still exports the bootstrap main scene; Track Lab pixels and exported-scene startup need manual review. No car, track editor, gameplay or vehicle physics included.

## Known limitations / future work

- Sampled ribbons are finite, uniform-width, no junction polygon union, UV/material authoring, underside thickness or guard rails. Overlapping branches/intersection ribbons are intentional fixture simplifications and may z-fight; they are not production pavement.
- Geometry seam validation is a socket/edge contract, not proof against all mesh intersection or collision tunneling; imported seams depend on authored accuracy.
- Routing is unweighted BFS with linear scans; no nearest-path query, lane-change logic, dynamic traffic occupancy, streaming or performance budget yet.
- Definitions are read-only by convention, not deep-frozen. No arbitrary untrusted GLB or Godot Resource loading; D3-13 will own bounded catalog serialization.
- One-sided static triangle collision; physics adhesion, contact and jump feasibility belong to D3-04/08.

## Provenance

Reviewed Bravado Good Driver at [311123dc078c9e869ae2a4c914f32796288f65a4](https://github.com/bravado/good-driver/tree/311123dc078c9e869ae2a4c914f32796288f65a4): docs/road-graph.md, core/roads/lane_graph.gd and core/roads/road_pose.gd. Reused concepts: stable directed path IDs, distance-based sampling, explicit seam checks, sorted adjacency, minimum-transition BFS, no renderer coupling. New implementation, no copied source or external runtime dependency; extends the concepts to full rigid 3D frames, independent physics ribbons, optional airborne paths and separate gameplay resources. All modular fixture geometry and the GLB pad are newly authored for this work. No third-party game assets or license grant.
