# Development and validation

## Setup (Linux x86_64)

Install GNU Make, Bash, Python 3, curl, unzip, coreutils, Node/npm and normal
Godot Linux graphics/audio libraries. The exact standard Godot 4.7.2 stable
editor and matching templates are installed with:

    make toolchain
    make version
    make check

The installer checks both upstream SHA-256 digests before extraction, checks
the actual official executable version, installs the editor without sudo
into .toolchain/bin, and installs selected templates under the XDG data
directory (default ~/.local/share/godot/export_templates/4.7.2.stable).
For headless-only development use INSTALL_EXPORT_TEMPLATES=false make toolchain.
Use GODOT=/absolute/path/to/godot for an existing official installation; install
matching standard templates through Godot's template manager on other systems.
No Mono/.NET, unpinned fallback or silent downgrade. The Web preset enables
mobile VRAM compression; keep ETC2/ASTC import enabled in project settings.
The import target marks generated build/ and node_modules/ directories with
.gdignore so Godot does not scan generated exports or browser tooling assets.

    make run
    make editor
    make test
    make test SUITE=tests/bootstrap/test_scene.gd
    make linux
    make web
    make smoke-native
    npm install --no-save --no-package-lock playwright@1.56.1
    npx playwright install --with-deps --only-shell chromium
    make smoke-web
    make serve-web

Web server binds to loopback (default port 8765). Visit http://127.0.0.1:8765/.
Linux export is build/linux/drive3d.x86_64 plus its sibling PCK. Run it
without --headless for a real graphical check. Both should display DRIVE-3D,
the bootstrap status label and an empty dark background. There is no car yet.
Browser smoke checks actual Godot startup marker, WebGL2 canvas, reload,
non-isolated HTTP, local-only requests and portrait/landscape resizing.
Steering, pedals, focus-loss input and gameplay checks belong to later issues.

## Tests

Each tests/**/test_*.gd is executed as a fresh headless process in sorted
relative path order, after project import. No registry to edit. Helper scripts
and fixtures must not use test_*.gd names unless runnable. For example:

    extends SceneTree

    func _initialize() -> void:
        call_deferred("_run")

    func _run() -> void:
        var ok: bool = Engine.physics_ticks_per_second == 60
        if ok:
            print("DRIVE3D_TEST_OK")
        else:
            push_error("Unexpected physics tick rate")
        quit(0 if ok else 1)

Use explicit conditions instead of relying on assert (which can interrupt a
suite). Missing marker, engine errors, nonzero exit, timeout and no matching
tests all fail. A suite has 120 seconds; logs preserve per-path identity.
make check runs full regression by default, Python infrastructure tests,
source startup and a clean external addon-only consumer import. Do not use
SUITE with make check for a full validation report. CI runs checks and both
exports on PRs and master; artifacts are logs/screenshots, not public releases.

## Platform and device matrix

| Target | Bootstrap gate | Later acceptance |
| --- | --- | --- |
| Linux x86_64 | Headless native release boot in CI; manual graphical boot | Desktop GPU, keyboard, gamepad |
| Chromium desktop | WebGL2, HTTP without isolation headers, reload, resize | Controls, offline gameplay, performance |
| Android Chrome | Manual Web portrait/landscape on real device | Touch, interruptions, thermal/performance |
| iOS Safari | Manual Web compatibility when device available | Touch and memory limits |
| Android native | Deferred; install official Android templates, JDK 17 and SDK and configure Godot export settings before adding an APK preset | Signed dev APK and actual device |
| Windows/macOS | Optional manual editor/native validation | Review export support |

No Android build or device test is claimed by D3-01. No release signing.
For phone Web tests use an explicitly authorized LAN/HTTPS server, not a
public deployment. Use a trusted local certificate where required.

## Reference performance protocol (targets, not measurements)

Record exact commit, Godot version, OS, CPU/GPU/RAM, driver, browser/device,
power state, resolution, rendering settings, scene and car count. For the
future Arcade GP reference use 8 active cars, 1280x720 desktop and actual
mobile viewport; record a separate 40-car stretch test only after baseline.
Warm up 30 seconds, collect at least 120 seconds, repeat three times on each
agreed device. Record frame-time p50/p95/p99, FPS, physics and rendering
time, peak memory, dropped ticks and browser errors. Targets: desktop 60 FPS,
mobile/Web at least 30 FPS, with p95 frame-time budgets 16.7/33.3 ms
respectively. Record worst run, no hidden resolution changes. D3-16 owns
actual reference device selection, measured budgets and release gate.
The empty bootstrap scene is only a startup test, not a performance result.
