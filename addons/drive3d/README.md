# DRIVE-3D addon

Copy this directory into a consumer project's addons/drive3d/ directory. No
demo scenes, autoloads, global InputMap actions, external repositories or
native extensions are required. The optional editor plugin is currently a
no-op; it need not be enabled for runtime use.

Use the Drive3D-prefixed public types under core/ and vehicle/. See
[API v1](API.md) for exact signatures, lifecycle, units and backend contracts.
The mock backend is a contract fixture, not physical vehicle dynamics.
