#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
KIZU="${KIZU:-$HOME/.local/opt/kizu-v0.23.0/bin/kizu}"
LIMIT=1.0
RATIO=1.2

mkdir -p .build/bench
TIMEFORMAT=%R

median3() {
    local name="$1" t=()
    for _ in 1 2 3; do
        t+=("$({ time ".build/bench/$name" >/dev/null; } 2>&1)")
    done
    printf '%s\n' "${t[@]}" | sort -n | sed -n 2p
}

names=()
for f in bench/*.kizu; do
    names+=("$(basename "$f" .kizu)")
done

declare -A secs
for n in "${names[@]}"; do
    "$KIZU" build --target native --opt --package . "bench/$n.kizu" -o ".build/bench/$n" >/dev/null
    secs[$n]="$(median3 "$n")"
done

fail=0
printf '%-26s %8s  %s\n' file seconds result
for n in "${names[@]}"; do
    s="${secs[$n]}"
    result=ok
    if [ "$n" != heap_handwritten ] && awk -v s="$s" -v l="$LIMIT" 'BEGIN { exit !(s > l) }'; then
        result="NG (> ${LIMIT}s)"
        fail=1
    fi
    if [ "$n" = heap_struct ] && awk -v s="$s" -v h="${secs[heap_handwritten]}" -v x="$RATIO" 'BEGIN { exit !(s > h * x) }'; then
        result="NG (> ${RATIO}x heap_handwritten)"
        fail=1
    fi
    if [ "$n" = heap_handwritten ]; then
        result=baseline
    fi
    printf '%-26s %8s  %s\n' "$n" "$s" "$result"
done
exit "$fail"
