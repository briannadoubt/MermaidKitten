#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

generator="${1:-.build/release/MermaidGenerator}"
fixture="Tests/Fixtures/Diagrams"
actual="$(mktemp)"
expected="$(mktemp)"
trap 'rm -f "$actual" "$expected"' EXIT

# The --output route writes the diagram without printf's trailing newline.
printf '%s' "$(cat "$fixture/Expected.md")" > "$expected"
"$generator" "$fixture/Input" --title "MermaidKitten fixture" --output "$actual"
diff -u "$expected" "$actual"
