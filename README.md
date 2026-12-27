# spark

AWS Lambda support for [Blood](https://github.com/anomalyco/blood). The `lambda` package
implements the Lambda Runtime API, so a function compiles to a single `bootstrap` binary for the
`provided.al2023` runtime.

```blood
pub fn main() fails { lambda.RuntimeError } {
    provide { std.sys.Host, lambda.Runtime.Live } {
        lambda.run { g: Greeting, ctx => try greet(g, ctx) }?
    }
}
```

See [`lambda/README.md`](lambda/README.md) for the API.

> Blood is pre-alpha and so is this. It's pinned to Blood 0.0.24.

## Layout

```
lambda/            the library
examples/hello     direct invocation, JSON in and out
examples/s3        S3 event notifications
examples/http_api  API Gateway / function URL handler
build/             image for building functions (provided:al2023 + Clang 20 + Blood)
scripts/           build.sh, rie.sh, e2e.sh
events/            sample payloads
```

## Requirements

- Blood 0.0.24 and Clang 16+ to run the unit tests
- Docker to build functions and run them under the
  [Runtime Interface Emulator](https://github.com/aws/aws-lambda-runtime-interface-emulator)

## Tests

```sh
blood test        # unit tests for the library and examples
scripts/e2e.sh    # builds each example, runs it under RIE, checks the responses
```

`e2e.sh` listens on port 9123 (set `RIE_PORT` to change it) and writes each emulator log to
`dist/<example>/rie.log`.

## Building a function

```sh
scripts/build.sh hello
```

This writes `dist/hello/bootstrap` and `dist/hello/function.zip`. The compile runs inside
`public.ecr.aws/lambda/provided:al2023`, so the binary is linked against the glibc Lambda uses.
The first run builds the `blood-lambda-build:0.0.24` image from `build/`.

The binary targets the CPU architecture of the machine running Docker. On x86-64 Blood's default
target requires AVX2, which Lambda's x86_64 hosts have; `BLOOD_CPU=generic` removes the
requirement.

To run a built function locally:

```sh
scripts/rie.sh hello
curl localhost:9000/2015-03-31/functions/function/invocations -d @events/hello.json
```

## Deploying

```sh
aws lambda create-function --function-name hello \
  --runtime provided.al2023 --architectures x86_64 --handler bootstrap \
  --zip-file fileb://dist/hello/function.zip \
  --role arn:aws:iam::<account>:role/<role>

aws lambda invoke --function-name hello --payload fileb://events/hello.json out.json
```

## Adding a function

Make a directory under `examples/` with a `package.blood`:

```blood
Package {
    name: "orders"
    entry: "orders.main"
    caps: [.Net, .Env, .Clock, .Stdio]
    deps: [Dep { name: "lambda", caps: [.Net, .Env, .Clock, .Stdio] }]
}
```

Write a `main` that calls `lambda.run`, `lambda.run_async` or `lambda.http.serve`, then run
`scripts/build.sh orders`.

## License

MIT. See [LICENSE](LICENSE).
