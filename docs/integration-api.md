# D3-02 / D3-07 combined API v1

Integrates the exact reviewed vehicle head 372bc16015aaaa496a85016c64d23ae2e47021a3 and track head a8e224cbb10a3b0cc7c3ff20c87f02b1ad2c8c39 from the D3-01 bootstrap. See [vehicle API](../addons/drive3d/API.md) and [track API](track-api.md) for the unchanged public classes and lifecycle.

## Shared boundary

- Both modules use Drive3DContract.valid_id(StringName). Required track, piece, socket, surface, directed path, seam endpoint, checkpoint, spawn, racing line and maneuver IDs are nonempty and edge-trimmed; invalid input is rejected, never normalized. Surface effect tags use the same rule. Internal whitespace remains legal under the existing contract. Optional path IDs and navigation surface hints may be empty; imported_surface_id may be empty only without an imported scene. Existing namespace uniqueness and reference resolution remain independent of syntax.
- Drive3DTrackFrame.valid_pose delegates to Drive3DContract.valid_pose. Proper finite rigid transforms only; +X right, +Y local up/normal, -Z forward, SI metres. Inversion is a proper rotation, not reflection. Seam tolerance (1 mm, axis dot >= .999) is a separate continuity test. Track root is caller-owned and must be rigid; piece transforms are track-local; samples/checkpoints/spawns are track-root-local. Transform positions and normals to world when consuming them; do not force global Y.
- Build only validated definitions. Generated static bodies expose drive3d_surface_id as StringName. Trusted imported static-body overrides must be String or StringName, syntactically valid and resolve to a defined surface. Builder.surface_id returns empty for missing, wrong-type or malformed metadata; it cannot identify an unresolved but syntactically valid ID. Contact adapters must resolve it against the applicable definition and use empty for unknown. Never use a navigation surface hint as a contact.
- Publish actual world contact position, unit normal and resolved ID through WheelState on the backend's candidate snapshot, then commit through the existing clock. Ungrounded contact has empty ID and zero position/normal. No dependency from the vehicle API on tracks, or from tracks on vehicle types. The shared core helper is not a simulation owner.
- Assisted graph-position capability carries the exact directed path ID and distance; no physical backend may claim it. After finish_tick, a trusted adapter may publish the validated checkpoint ID at the committed tick; crossing detection, deduplication beyond the existing per-tick contract, lap and scoring are not implemented.

## Acceptance gates

Run make toolchain, make check (discovered suites, blank addon import and external consumer), make smoke-native and make smoke-web with pinned browser dependencies. The existing Track Lab, mock consumer and bootstrap remain independent. The integration suite rejects malformed authored IDs and imported collider metadata, compares rigid frames, and publishes directed path/checkpoint IDs; geometry suite feeds real ray-hit collider metadata into a test-only physical-capability backend candidate and checks committed wheel state/events. This is not a new physical dynamics implementation.

## Remaining limitations

No vehicle forces, physical integration/freeze scheduling, track editor, gameplay, AI, routing weights or collision-layer policy. Imported scenes are trusted; no arbitrary scene/script sandbox and no general validation of imported mesh transform fidelity. Root rigidity is a host obligation. Geometry does not weld intersections; airborne routes are not jump feasibility guarantees. Existing native/Web smoke runs exercise bootstrap, not manual Track Lab rendering; visually inspect Track Lab separately. No cross-platform physical determinism claim.

## D3-05 material lookup

PhysicalDynamics.surface_exists remains the authority for resolving collider IDs.
Optionally provide surface_properties(id: StringName) -> Drive3DSurfaceDefinition,
for example a callable returning track.surface(id). Invalid/mismatched/unknown
resources fall back to neutral grip and profile rolling resistance. D3-08 owns
actual surface catalog, collision and stunt recovery. See handling-api.md.

## D3-14 logical traffic and replay seam

Assisted graph commands and logical observations extend vehicle API v1
additively. No physical capabilities, wheel states or separate simulation
clock are introduced. Authored adjacency and traffic reservations are
logical metadata and never substitute for surface contact. See
[assisted API](assisted-api.md) for the fixed-tick and replay contracts.
