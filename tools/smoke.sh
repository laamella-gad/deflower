#!/bin/sh
# Runs `--verify` with the given Deflower on every .flo file in tests/resources, in a copy
# of it, and writes what each run printed, its exit code and its <name>_out/ files under the
# second argument. CI compares what the Windows build writes with the Linux build's.
set -eu
exe=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
results=$2
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
cp -r "$root/tests/resources" "$work/resources"
rm -rf "$results"
mkdir -p "$results"
for flo in "$work"/resources/*/*.flo; do
    dir=$(dirname "$flo")
    name=$(basename "$dir")-$(basename "$flo" .flo)
    mkdir -p "$results/$name"
    status=0
    out="$(basename "$flo" .flo)_out"
    (cd "$dir" && rm -rf "$out" && "$exe" --verify "$(basename "$flo")") > "$results/$name/printed.txt" 2>&1 || status=$?
    echo "exit $status" >> "$results/$name/printed.txt"
    if [ -d "$dir/$out" ]; then
        cp -r "$dir/$out" "$results/$name/out"
    fi
done
rm -rf "$work"
