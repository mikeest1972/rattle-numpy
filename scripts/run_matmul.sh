#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
#
# Builds and runs examples/matmul, then compares its output with the Python reference.
#
#   scripts/run_matmul.sh            # build with proofs, through Bazel (slow the first time)
#   scripts/run_matmul.sh unproved   # skip proofs: fastest, but Rattle promises nothing then
#
# Needs a built Rattle compiler. Set RATTLE_DIR to the `rattle/` folder of your checkout of
# anthropics/rattle; it defaults to ../rattle/rattle, next to this repository.

set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
rattle_dir="${RATTLE_DIR:-$here/../rattle/rattle}"
mode="${1:-proved}"
out="$here/build/matmul.txt"
mkdir -p "$here/build"

if [[ ! -x "$rattle_dir/build/rattle" ]]; then
    echo "No compiler at $rattle_dir/build/rattle." >&2
    echo "Build Rattle first (see its README), or set RATTLE_DIR." >&2
    exit 1
fi

case "$mode" in
    proved)
        (cd "$here" && bazel run //examples/matmul) | tee "$out"
        ;;
    unproved)
        libs=(core os access heap global alloc std)
        (cd "$rattle_dir" && bazel build --output_groups=code $(printf '//library/%s ' "${libs[@]}"))
        interfaces=()
        for c in "${libs[@]}"; do
            interfaces+=("$c=$rattle_dir/bazel-bin/library/$c/$c.rti")
        done
        "$rattle_dir/build/rattle" build --unproved --crate-name matmul --output "$here/build/matmul" \
            --library-crates "$(IFS=,; echo "${libs[*]}")" \
            "${interfaces[@]}" \
            "ndarray=$here/ndarray/src/lib.rt,core,std" \
            "matmul=$here/examples/matmul/src/main.rt,core,std,ndarray"
        "$here/build/matmul" | tee "$out"
        ;;
    *)
        echo "usage: $0 [proved|unproved]" >&2
        exit 2
        ;;
esac

echo
if diff <(python3 "$here/scripts/matmul_reference.py") "$out" >/dev/null; then
    echo "Matches the Python reference."
else
    echo "Differs from the Python reference:" >&2
    diff <(python3 "$here/scripts/matmul_reference.py") "$out" >&2 || true
    exit 1
fi
