#!/bin/sh
# scripts/rie.sh PACKAGE [PORT]: runs dist/PACKAGE/bootstrap under the Lambda Runtime Interface
# Emulator in the provided.al2023 image, in the foreground. Invoke it from another shell:
#
#   curl -s localhost:9000/2015-03-31/functions/function/invocations -d @events/hello.json
set -eu
pkg=${1:?usage: scripts/rie.sh PACKAGE [PORT]}
port=${2:-9000}
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
docker=${DOCKER:-docker}
[ -x "$root/dist/$pkg/bootstrap" ] || { echo "no dist/$pkg/bootstrap: run scripts/build.sh $pkg" >&2; exit 1; }
exec $docker run --rm -p "127.0.0.1:$port:8080" \
  -e AWS_LAMBDA_FUNCTION_NAME="$pkg" \
  -e AWS_LAMBDA_FUNCTION_TIMEOUT=10 \
  -v "$root/dist/$pkg:/var/task:ro" \
  public.ecr.aws/lambda/provided:al2023 bootstrap
