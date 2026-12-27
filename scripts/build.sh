#!/bin/sh
# scripts/build.sh PACKAGE [ENTRY]: builds a function's `bootstrap` inside the Lambda base image
# and writes dist/PACKAGE/{bootstrap,function.zip}.
#
#   scripts/build.sh hello
#
# DOCKER overrides the container command (DOCKER=podman). BLOOD_CPU passes through, so
# BLOOD_CPU=generic builds for x86-64 CPUs without AVX2.
set -eu
pkg=${1:?usage: scripts/build.sh PACKAGE [ENTRY]}
entry=${2:-$pkg.main}
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
docker=${DOCKER:-docker}
image=${BLOOD_LAMBDA_IMAGE:-blood-lambda-build:0.0.24}

if ! $docker image inspect "$image" >/dev/null 2>&1; then
  $docker build -t "$image" "$root/build"
fi

$docker run --rm \
  -u "$(id -u):$(id -g)" \
  -e BLOOD_CPU="${BLOOD_CPU:-}" \
  -v "$root:/src" \
  -v blood-lambda-cache:/cache \
  "$image" "$entry" "dist/$pkg"
