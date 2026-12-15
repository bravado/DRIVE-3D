# Physical chassis (D3-04)

Install by copying the standalone addons/drive3d directory into a Godot
4.7.2 project. No demo, autoload, input map or track dependency.

Use Drive3DPhysicsHost as the sole session clock driver and
Drive3DPhysicalDynamics per actor. Configure host and optional
surface_exists Callable before clock.spawn. Default chassis layer 2,
mask 3, wheel ray mask 1. Mutate lifecycle only before first tick or
from host.tick_boundary; never call clock.advance or finish_tick.
The host finishes the previous real engine step, emits the committed
boundary, begins the next tick, and the engine integrates after the
callback. Shut down at a boundary. Use actor snapshots for consumers.

Ray contacts use chassis-local down, actual hit normal, resolved
drive3d_surface_id metadata and independent bounded suspension forces.
force_samples() returns detached pre-step diagnostics;
completed_integrations() counts successful engine completions.
Provisional traction is replaceable by D3-05, not a production tire model.
See repository docs/chassis-api.md for exact configuration, limitations,
acceptance tests and local Driving Lab instructions.
