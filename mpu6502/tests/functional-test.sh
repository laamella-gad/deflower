#!/bin/sh
# Runs Klaus Dormann's 6502 functional test on the emulator. The test binary (GPL-3, not in
# this repository) is downloaded into mpu6502/tests/klaus/ the first time and checked against
# its known SHA-256. PST is the Pasthon compiler.
set -e
cd "$(dirname "$0")"
dir=$(pwd)
pst=${PST:-$(command -v pst || echo "$dir/../../../turbo_pasthon/build/pst")}
bin=klaus/6502_functional_test.bin
sum=fa12bfc761e6f9057e4cc01a665a7b800ff01ae91f598af1e39a1201d01953fd
if [ ! -f "$bin" ]; then
    mkdir -p klaus
    curl -fsSL -o "$bin.part" \
        https://github.com/Klaus2m5/6502_65C02_functional_tests/raw/master/bin_files/6502_functional_test.bin
    mv "$bin.part" "$bin"
fi
echo "$sum  $bin" | sha256sum -c --quiet - || { echo "$bin isn't the expected test binary" >&2; exit 2; }
"$pst" release FunctionalTest.pst -o klaus/FunctionalTest
klaus/FunctionalTest "$bin"
