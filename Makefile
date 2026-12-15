.DEFAULT_GOAL := help
.NOTPARALLEL:
SHELL := /bin/bash
GODOT ?= $(if $(wildcard .toolchain/bin/godot),$(CURDIR)/.toolchain/bin/godot,godot)
PYTHON ?= python3
PORT ?= 8765
RUN_ARGS ?=
SUITE ?=
CHECKED = $(PYTHON) tools/run_checked.py
WEB_EXPORT = build/web/index.html
LINUX_EXPORT = build/linux/drive3d.x86_64

.PHONY: help toolchain version import test check run editor web linux build serve-web smoke-native smoke-web clean-build
help:
	@echo 'DRIVE-3D: make toolchain run editor test check web linux build serve-web smoke-native smoke-web'
	@echo 'Override GODOT=/absolute/path/to/godot, PORT=8765, SUITE=tests/.../test_name.gd'

toolchain:
	bash ci/install-godot.sh

version:
	@set -euo pipefail; actual="$$("$(GODOT)" --headless --version)"; echo "$$actual"; [[ "$$actual" =~ ^4\.7\.2\.stable\.official\.[0-9a-f]+$$ ]]

import: version
	@mkdir -p build
	@touch build/.gdignore
	@if [ -d node_modules ]; then touch node_modules/.gdignore; fi
	$(CHECKED) --log build/logs/import.log -- "$(GODOT)" --headless --path . --import

test: import
	$(PYTHON) tools/run_tests.py --godot "$(GODOT)" $(if $(SUITE),--suite "$(SUITE)")

check: test
	$(PYTHON) -m unittest discover -s tools -p 'test_*.py'
	bash -n ci/install-godot.sh
	$(CHECKED) --log build/logs/startup.log --marker DRIVE3D_READY --timeout 30 -- "$(GODOT)" --headless --path . --quit-after 120
	$(PYTHON) tools/check_addon.py --godot "$(GODOT)"

run: import
	"$(GODOT)" --path . $(RUN_ARGS)

editor: import
	"$(GODOT)" --editor --path .

web: import
	rm -rf build/web
	mkdir -p build/web
	$(CHECKED) --log build/logs/export-web.log --timeout 180 -- "$(GODOT)" --headless --path . --export-release Web $(WEB_EXPORT)
	test -s $(WEB_EXPORT) && test -s build/web/index.js && test -s build/web/index.wasm && test -s build/web/index.pck

linux: import
	rm -rf build/linux
	mkdir -p build/linux
	$(CHECKED) --log build/logs/export-linux.log --timeout 180 -- "$(GODOT)" --headless --path . --export-release Linux $(LINUX_EXPORT)
	test -s $(LINUX_EXPORT) && test -x $(LINUX_EXPORT) && test -s build/linux/drive3d.pck

build: linux web

serve-web: web
	$(PYTHON) -m http.server $(PORT) --bind 127.0.0.1 --directory build/web

smoke-native: linux
	$(CHECKED) --log build/logs/native.log --marker DRIVE3D_READY --timeout 30 -- $(LINUX_EXPORT) --headless --quit-after 120

smoke-web: web
	$(PYTHON) tools/web_smoke.py

clean-build:
	rm -rf build
