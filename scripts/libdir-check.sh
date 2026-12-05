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
    echo "libdir $n: $(".build/libdir/out/$n")"
done
