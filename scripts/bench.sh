#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
KIZU="${KIZU:-$HOME/.local/opt/kizu-v0.23.0/bin/kizu}"
LIMIT=1.0
RATIO=1.2
RUNS=5
DIR=.build/bench

mkdir -p "$DIR"
TIMEFORMAT=%R

baseline_of() {
    case "$1" in
        heap_struct) echo heap_official ;;
        heap_struct_2m) echo heap_official_2m ;;
        *) echo "" ;;
    esac
}

is_baseline() {
    case "$1" in
        heap_official | heap_official_2m) return 0 ;;
        *) return 1 ;;
    esac
}

run_once() {
    local name="$1"
    if ! { time "$DIR/$name" >"$DIR/$name.out" 2>"$DIR/$name.err"; } 2>"$DIR/$name.time"; then
        echo "bench: $name failed" >&2
        cat "$DIR/$name.err" >&2
        exit 1
    fi
    if [ ! -s "$DIR/$name.out" ]; then
        echo "bench: $name printed no checksum" >&2
        exit 1
    fi
}

median() {
    local name="$1" times=()
    for _ in $(seq "$RUNS"); do
        run_once "$name"
        times+=("$(cat "$DIR/$name.time")")
    done
    MEDIAN="$(printf '%s\n' "${times[@]}" | sort -n | sed -n "$(((RUNS + 1) / 2))p")"
}

names=()
for f in bench/*.kizu; do
    names+=("$(basename "$f" .kizu)")
done

declare -A secs
for n in "${names[@]}"; do
    "$KIZU" build --target native --opt --package . "bench/$n.kizu" -o "$DIR/$n" >/dev/null
    median "$n"
    secs[$n]="$MEDIAN"
done

fail=0
printf '%-22s %8s  %s\n' file seconds result
for n in "${names[@]}"; do
    s="${secs[$n]}"
    result=ok
    if is_baseline "$n"; then
        result=baseline
    else
        case "$n" in
            *_2m) ;;
            *)
                if awk -v s="$s" -v l="$LIMIT" 'BEGIN { exit !(s > l) }'; then
                    result="NG (> ${LIMIT}s)"
                    fail=1
                fi
                ;;
        esac
        base="$(baseline_of "$n")"
        if [ -n "$base" ]; then
            ratio="$(awk -v s="$s" -v b="${secs[$base]}" 'BEGIN { printf "%.2f", s / b }')"
            if awk -v s="$s" -v b="${secs[$base]}" -v x="$RATIO" 'BEGIN { exit !(s > b * x) }'; then
                result="NG (${ratio}x $base > ${RATIO}x)"
                fail=1
            elif [ "$result" = ok ]; then
                result="ok (${ratio}x $base)"
            fi
        fi
    fi
    printf '%-22s %8s  %s\n' "$n" "$s" "$result"
done
exit "$fail"
