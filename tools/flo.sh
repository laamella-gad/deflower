#!/bin/sh
# Generates the .flo parser in src/flo/ from flo.ldb, with Lindeboom's Pasthon version
# built from LINDEBOOM_SRC (default ../lindeboom). PST is the Pasthon compiler.
set -e
cd "$(dirname "$0")/.."
PST=${PST:-$(command -v pst || echo ../turbo_pasthon/build/pst)}
LINDEBOOM_SRC=$(realpath "${LINDEBOOM_SRC:-../lindeboom}")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Lindeboom finds its runtime next to the program.
ln -s "$LINDEBOOM_SRC/pasthon/runtime" "$work/runtime"
"$PST" build "$LINDEBOOM_SRC/pasthon/generator/Lindeboom.pst" --unchecked -o "$work/lindeboom-pst"
"$work/lindeboom-pst" gen --standalone -o src/flo src/flo/flo.ldb
