#!/bin/sh
# scripts/e2e.sh [PACKAGE...]: builds each example in the Lambda base image, runs it under the
# Runtime Interface Emulator, sends it the events in events/, and checks the answers.
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
docker=${DOCKER:-docker}
port=${RIE_PORT:-9123}
url="http://127.0.0.1:$port/2015-03-31/functions/function/invocations"
failures=0

start() {
  $docker rm -f "blood-e2e-$1" >/dev/null 2>&1 || true
  $docker run -d --name "blood-e2e-$1" -p "127.0.0.1:$port:8080" \
    -e AWS_LAMBDA_FUNCTION_NAME="$1" -e AWS_LAMBDA_FUNCTION_TIMEOUT=10 \
    -v "$root/dist/$1:/var/task:ro" public.ecr.aws/lambda/provided:al2023 bootstrap >/dev/null
  i=0
  until curl -s -o /dev/null "http://127.0.0.1:$port/" 2>/dev/null; do
    i=$((i + 1)); [ "$i" -lt 50 ] || { echo "RIE did not start for $1" >&2; exit 1; }
    sleep 0.1
  done
}

stop() {
  $docker logs "blood-e2e-$1" > "$root/dist/$1/rie.log" 2>&1 || true
  $docker rm -f "blood-e2e-$1" >/dev/null 2>&1 || true
}

# expect NAME DATA_ARG SUBSTRING: invokes with curl's DATA_ARG (`@file` or text) and checks the
# answer contains SUBSTRING.
expect() {
  got=$(curl -s --max-time 20 "$url" --data-binary "$2")
  case "$got" in
    *"$3"*) printf '  ok    %s\n' "$1" ;;
    *) printf '  FAIL  %s\n        want: %s\n        got:  %.300s\n' "$1" "$3" "$got"; failures=$((failures + 1)) ;;
  esac
}

pkgs=${*:-hello s3 http_api}
for pkg in $pkgs; do
  echo "== $pkg"
  "$root/scripts/build.sh" "$pkg" >/dev/null
  start "$pkg"
  case "$pkg" in
    hello)
      expect "sync invoke" "@$root/events/hello.json" '"message":"Hello, Ada!"'
      expect "handler error" "@$root/events/hello-invalid.json" '"errorType":"GreetError.EmptyName"'
      expect "invalid event" "not json" '"errorType":"Runtime.InvalidEvent"'
      big=$(head -c 150000 /dev/zero | tr '\0' 'x')
      printf '{"name":"%s"}' "$big" > "$root/dist/hello/big.json"
      expect "150 KB chunked payload" "@$root/dist/hello/big.json" "Hello, $(printf '%.64s' "$big")"
      ;;
    s3)
      expect "put notification" "@$root/events/s3-put.json" 'null'
      expect "unexpected key" "@$root/events/s3-unexpected.json" '"errorType":"UploadError.UnexpectedKey"'
      ;;
    http_api)
      expect "format 2.0 POST" "@$root/events/http-v2.json" '"statusCode":201'
      expect "format 2.0 body" "@$root/events/http-v2.json" '"body":"{\"id\":2,\"title\":\"ship it\",\"done\":false}"'
      expect "format 1.0 GET" "@$root/events/http-v1.json" '"multiValueHeaders":{"content-type":["application/json"]}'
      ;;
  esac
  stop "$pkg"
  grep -h "lambda:\|REPORT" "$root/dist/$pkg/rie.log" | sed 's/^/        /' | head -8
done

[ "$failures" -eq 0 ] && echo "all passed" || { echo "$failures failed"; exit 1; }
