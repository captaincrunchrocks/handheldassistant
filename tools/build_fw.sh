#!/bin/sh
# Builds the three firmware images into $1 (default: dist). Needs arduino-cli with
# esp32 3.3.13 and GxEPD2 1.6.9. The builds don't depend on each other, so they run together.
set -e
cd "$(dirname "$0")/.."
OUT=$(mkdir -p "${1:-dist}" && cd "${1:-dist}" && pwd); V=$(cat VERSION)
S=PSRAM=opi,PartitionScheme=app3M_fat9M_16MB
one() {  # name sketch fqbn flags
  arduino-cli compile -b "$3" --build-path "$OUT/.b-$1" \
    --build-property "compiler.cpp.extra_flags=-DFW_VERSION=\"$V\" $4" "firmware/$2" > "$OUT/$1.log" 2>&1 \
    || { cat "$OUT/$1.log"; return 1; }
  cp "$OUT/.b-$1/$2.ino.bin" "$OUT/$1.bin"
  cp "$OUT/.b-$1/$2.ino.merged.bin" "$OUT/$1-usb-first-time.bin"
  echo "$1 $(wc -c < "$OUT/$1.bin") bytes"
}
X=esp32:esp32:XIAO_ESP32S3_Plus:$S
one display-p5 display "$X" "-DPANEL=5" & A=$!
one display-p6 display "$X" "-DPANEL=6" & B=$!
one remote remote "esp32:esp32:esp32s3:$S,FlashSize=16M,CDCOnBoot=cdc" "" & C=$!
R=0; wait $A || R=1; wait $B || R=1; wait $C || R=1
exit $R
