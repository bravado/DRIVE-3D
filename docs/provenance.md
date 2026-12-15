# Upstream provenance

D3-01 uses original bootstrap code and adapts development conventions from
the following Bravado repositories. No external runtime code, assets, game
content or license grants are included.

| Reference commit | Paths reviewed | Influence |
| --- | --- | --- |
| [ACTION-5 c9695cd8](https://github.com/bravado/ACTION-5/tree/c9695cd8f20faf2cc6760c8a12ddcb5355ba838e) | Makefile, project.godot, export_presets.cfg, ci/install-godot.sh, ci/browser-smoke.mjs, tools/check_godot_log.py, tests/run_all.gd, .github/workflows/godot-ci.yml, AGENTS.md | Import-first Make, log validation, addon isolation, browser rendering check |
| [Good Driver 311123dc](https://github.com/bravado/good-driver/tree/311123dc078c9e869ae2a4c914f32796288f65a4) | Same paths as above | Linux/Web presets, non-threaded Web, 60 Hz, loopback serving, viewport resize and startup marker |

The references include their own LICENSE files; no license is adopted for
DRIVE-3D without owner approval. The new runner, installer digest verification,
bootstrap demo and test discovery are implemented here. No reference repository
is needed to build or consume the addon. Future copied code/assets must record
exact path, commit, license and required notices before inclusion.

Godot standard 4.7.2-stable, published August 18, 2026:
https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable
The official release API provides SHA-256 asset digests for both archives
recorded in ci/godot.sha256; CI verifies bytes against these committed pins.
Godot is installed externally; its binaries are not redistributed here.
Playwright 1.56.1 is a test-only dependency, installed outside source control.
No public release or license grant is authorized by this bootstrap.
