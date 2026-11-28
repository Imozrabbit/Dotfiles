#!/usr/bin/env bash
set -euo pipefail

script_path=$(realpath -- "${BASH_SOURCE[0]}")
exec python3 -B "${script_path%/*}/apply.py" "$@"
