#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
KIZU="${KIZU:-$HOME/.local/opt/kizu-v0.23.0/bin/kizu}"

dirs=()
for d in src tests bench; do
    if [ -d "$d" ]; then
        dirs+=("$d")
    fi
done

files=()
if [ "${#dirs[@]}" -gt 0 ]; then
    while IFS= read -r f; do
        files+=("$f")
    done < <(find "${dirs[@]}" -name '*.kizu' | sort)
fi

if [ "${#files[@]}" -gt 0 ]; then
    "$KIZU" fmt --check "${files[@]}"
fi
"$KIZU" lint .
echo "lint: ok"

for t in tests/*_test.kizu; do
    [ -e "$t" ] || continue
    "$KIZU" test --package . "$t"
done
echo "test: ok"

expect_line() {
    head -n 1 "${1%.kizu}.expect"
}

for f in tests/compile_fail/*.kizu; do
    [ -e "$f" ] || continue
    want="$(expect_line "$f")"
    if err="$("$KIZU" check --package . "$f" 2>&1 >/dev/null)"; then
        echo "compile_fail: $f compiled" >&2
        exit 1
    fi
    if ! grep -qF -- "$want" <<<"$err"; then
        echo "compile_fail: $f: stderr lacks: $want" >&2
        echo "$err" >&2
        exit 1
    fi
done
echo "compile_fail: ok"

for f in tests/must_panic/*.kizu; do
    [ -e "$f" ] || continue
    want="$(expect_line "$f")"
    if err="$("$KIZU" run --package . "$f" 2>&1 >/dev/null)"; then
        echo "must_panic: $f exited 0" >&2
        exit 1
    fi
    if ! grep -qF -- "$want" <<<"$err"; then
        echo "must_panic: $f: stderr lacks: $want" >&2
        echo "$err" >&2
        exit 1
    fi
done
echo "must_panic: ok"
