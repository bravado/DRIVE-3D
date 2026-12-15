# DRIVE-3D development conventions

Read README.md (architecture, roadmap and dependencies) before working.
Use typed GDScript, SI units, +Y up, -Z forward, Compatibility and 60 Hz.
Keep reusable modules within addons/drive3d and composition in demos/.
No mandatory autoloads, global input assumptions, or cross-repository imports.
D3-02 owns the public API; coordinate shared contract and build changes.
Never add vehicle/gameplay/track code to the bootstrap milestone.

Add independent tests at tests/<module>/test_<name>.gd. Each is a standalone
SceneTree script with explicit exit status and DRIVE3D_TEST_OK on success.
Do not edit a central runner or use assertions that can hang without quitting.
Use seeded fixtures, explicit tolerances and positive/negative cases.
Run make check and the relevant exports/smoke. Record actual results only.

Do not commit .godot, build, toolchains, dependencies or credentials. Commit
Godot .uid sidecars when generated for source scripts, not import caches.
No publishing, license grants, merges or signing without owner approval.
See docs/development.md and docs/provenance.md.
