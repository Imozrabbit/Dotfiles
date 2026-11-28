#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
mkdir -p "$root/tmp/wallpaper-audit-fixes"
probe=$(mktemp -d "$root/tmp/wallpaper-audit-fixes/qml.XXXXXX")
trap 'rm -rf -- "$probe"' EXIT
module="$probe/imports/qs/core"
animations="$probe/imports/qs/animations"
mkdir -m 700 -p "$probe"/{home,cache,config,data,state,runtime,tmp} "$module" "$animations"

# Quickshell supplies qs.* imports at runtime; Qt Test needs a module index.
ln -s "$root/core/AppState.qml" "$root/core/Theme.qml" "$module/"
cat > "$module/qmldir" <<'EOF'
module qs.core
AppState AppState.qml
Theme Theme.qml
EOF
ln -s "$root/animations/"*.qml "$animations/"
cat > "$animations/qmldir" <<'EOF'
module qs.animations
GridAppear GridAppear.qml
GridDisplaced GridDisplaced.qml
GridRemove GridRemove.qml
EOF

export HOME="$probe/home" XDG_CACHE_HOME="$probe/cache" XDG_CONFIG_HOME="$probe/config"
export XDG_DATA_HOME="$probe/data" XDG_STATE_HOME="$probe/state" XDG_RUNTIME_DIR="$probe/runtime" TMPDIR="$probe/tmp"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QML_DISABLE_DISK_CACHE=1 QT_FORCE_STDERR_LOGGING=1

mkdir -p -- "$HOME/Pictures/Bookmarked" "$HOME/Pictures/Other"
"$(qmake6 -query QT_INSTALL_BINS)/qmltestrunner" -input "$root/tests" -import "$probe/imports" "$@"
