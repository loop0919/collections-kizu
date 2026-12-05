#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
KIZU="${KIZU:-$HOME/.local/opt/kizu-v0.23.0/bin/kizu}"
KIZU_HOME="$(dirname "$(dirname "$KIZU")")"

rm -rf .build/libdir
mkdir -p .build/libdir/collections .build/libdir/out
cp -r "$KIZU_HOME/lib/kizu/std" .build/libdir/std
cp kizu.toml .build/libdir/collections/
cp -r src .build/libdir/collections/src

for n in heap_int hash_map_struct; do
    KIZU_LIB_DIR="$PWD/.build/libdir" "$KIZU" build --target native --opt "bench/$n.kizu" -o ".build/libdir/out/$n" >/dev/null
    if ! out="$(".build/libdir/out/$n")"; then
        echo "libdir $n: the binary failed" >&2
        exit 1
    fi
    if [ -z "$out" ]; then
        echo "libdir $n: printed no checksum" >&2
        exit 1
    fi
    echo "libdir $n: $out"
done
