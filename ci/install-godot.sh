#!/usr/bin/env bash
# Linux x86_64 standard editor and matching official templates. No sudo.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
version=4.7.2
tag="$version-stable"
base="https://github.com/godotengine/godot-builds/releases/download/$tag"
prefix="$root/.toolchain"
mkdir -p "$prefix/bin" "$prefix/downloads"
cd "$prefix/downloads"

verified_download() {
    local file="$1"
    if ! grep -F "  $file" "$root/ci/godot.sha256" | sha256sum --check --status; then
        rm -f "$file"
        curl --fail --location --retry 3 --retry-all-errors --connect-timeout 20 --max-time 900 \
            --output "$file.part" "$base/$file"
        mv "$file.part" "$file"
    fi
    grep -F "  $file" "$root/ci/godot.sha256" | sha256sum --check
}

editor="Godot_v$tag"
verified_download "$editor"_linux.x86_64.zip
unzip -p "$editor"_linux.x86_64.zip "$editor"_linux.x86_64 > "$prefix/bin/godot"
chmod 755 "$prefix/bin/godot"
actual="$("$prefix/bin/godot" --headless --version)"
echo "$actual"
[[ "$actual" =~ ^4\.7\.2\.stable\.official\.[0-9a-f]+$ ]]

case "${INSTALL_EXPORT_TEMPLATES:-true}" in
    false) echo "DRIVE3D_TOOLCHAIN_OK editor-only"; exit 0 ;;
    true) ;;
    *) echo "INSTALL_EXPORT_TEMPLATES must be true or false" >&2; exit 2 ;;
esac
archive="$editor"_export_templates.tpz
verified_download "$archive"
data_home="$(python3 -c 'import os; print(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"))')"
dest="$data_home/godot/export_templates/$version.stable"
mkdir -p "$dest"
for file in version.txt linux_release.x86_64 linux_debug.x86_64 web_nothreads_release.zip web_nothreads_debug.zip; do
    unzip -p "$archive" "templates/$file" > "$dest/$file.part"
    test -s "$dest/$file.part"
    mv "$dest/$file.part" "$dest/$file"
done
[[ "$(tr -d '\r\n' < "$dest/version.txt")" == "$version.stable" ]]
echo "DRIVE3D_TOOLCHAIN_OK version=$actual templates=$dest"
