#!/bin/sh
# build-function ENTRY OUT_DIR: compiles ENTRY (such as `hello.main`) to OUT_DIR/bootstrap and
# zips it as OUT_DIR/function.zip, ready for `aws lambda create-function --runtime provided.al2023`.
set -eu
entry=${1:?usage: build-function ENTRY OUT_DIR}
out=${2:?usage: build-function ENTRY OUT_DIR}
mkdir -p "$out"
blood build "$entry" -o "$out/bootstrap"
chmod 755 "$out/bootstrap"
rm -f "$out/function.zip"
(cd "$out" && zip -q -X function.zip bootstrap)
ls -l "$out/bootstrap" "$out/function.zip"
