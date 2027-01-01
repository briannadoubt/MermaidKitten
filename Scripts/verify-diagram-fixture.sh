#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

generator="${1:-.build/release/MermaidGenerator}"
fixture="Tests/Fixtures/Diagrams"
actual="$(mktemp)"
expected="$(mktemp)"
scratch="$(mktemp -d)"
cleanup() {
    if [[ -d "$scratch/source/blocked" ]]; then
        chmod u+rwx "$scratch/source/blocked"
    fi
    rm -f "$actual" "$expected"
    rm -rf "$scratch"
}
trap cleanup EXIT

# The --output route writes the diagram without printf's trailing newline.
printf '%s' "$(cat "$fixture/Expected.md")" > "$expected"
"$generator" "$fixture/Input" --title "MermaidKitten fixture" --output "$actual"
diff -u "$expected" "$actual"

# Invalid source paths must fail without replacing an existing output diagram.
printf '%s' 'keep this diagram' > "$scratch/expected.md"
printf '%s' 'not a directory' > "$scratch/source.swift"
for invalid in "$scratch/missing" "$scratch/source.swift"; do
    cp "$scratch/expected.md" "$scratch/actual.md"
    if "$generator" "$invalid" --output "$scratch/actual.md" > "$scratch/log" 2>&1; then
        echo "FAIL: accepted invalid source path: $invalid" >&2
        exit 1
    fi
    cmp "$scratch/expected.md" "$scratch/actual.md"
done

# A traversal failure must also leave the output untouched, rather than
# generating a diagram from only the files that happened to be readable.
mkdir -p "$scratch/source/blocked"
printf '%s' 'struct Visible {}' > "$scratch/source/visible.swift"
printf '%s' 'struct Hidden {}' > "$scratch/source/blocked/hidden.swift"
chmod 000 "$scratch/source/blocked"
# A privileged runner may still be able to enumerate this directory.
if ! ls "$scratch/source/blocked" > /dev/null 2>&1; then
    cp "$scratch/expected.md" "$scratch/actual.md"
    if "$generator" "$scratch/source" --output "$scratch/actual.md" > "$scratch/log" 2>&1; then
        echo "FAIL: accepted a partially unreadable source directory" >&2
        exit 1
    fi
    cmp "$scratch/expected.md" "$scratch/actual.md"
fi
chmod u+rwx "$scratch/source/blocked"

# An empty, valid input directory still produces an empty diagram successfully.
mkdir "$scratch/empty"
"$generator" "$scratch/empty" --title "Empty fixture" --output "$scratch/actual.md"
printf '%s\n' '---' 'title: Empty fixture' '---' > "$scratch/expected.md"
printf '%s' 'classDiagram' >> "$scratch/expected.md"
cmp "$scratch/expected.md" "$scratch/actual.md"
