# lambda

A Lambda runtime for Blood. It talks to the [Runtime API] over a loopback socket using a small
HTTP/1.1 client of its own, so it doesn't depend on Blood's `http` or TLS packages.

```blood
namespace hello

@derive(std.Json)
pub struct Greeting { pub name: str }

@derive(std.Json)
pub struct Reply { pub message: str }

@derive(Copy, Show)
pub enum GreetError { EmptyName }

pub fn greet(g: Greeting, ctx: lambda.Context) -> Reply fails { GreetError } {
    if g.name.is_empty() { fail .EmptyName }
    Reply { message: "Hello, ${g.name} from ${ctx.function_name}" }
}

pub fn main() fails { lambda.RuntimeError } {
    provide { std.sys.Host, lambda.Runtime.Live } {
        lambda.run { g: Greeting, ctx => try greet(g, ctx) }?
    }
}
```

Handlers return a `Result`, which is why the call is wrapped in `try`. When a handler fails, the
failure is sent to Lambda as that invocation's error and the runtime moves on to the next
invocation. `errorType` is the failure's type and variant (`GreetError.EmptyName`) and
`errorMessage` is its `Show` output.

`run` only returns if the Runtime API can't be reached. `main` then exits and Lambda starts a new
execution environment.

## Running handlers

| Function | Handler type | For |
|---|---|---|
| `lambda.run` | `(In, Context) -> Result<Out, E>` | JSON events with a JSON result |
| `lambda.run_async` | `(In, Context) -> Result<(), E>` | Events whose result is discarded: async invokes, S3 |
| `lambda.http.serve` | `(http.Request, Context) -> Result<http.Response, E>` | API Gateway and function URLs |
| `lambda.run_bytes` | `([u8], Context) -> Result<Vec<u8>, E>` | Non-JSON payloads |
| `lambda.run_raw` | `([u8], Context) -> Result<Vec<u8>, ErrorReport>` | Setting `errorType` yourself |

`In` and `Out` can be any `@derive(std.Json)` type, or `std.json.Value`. A payload that doesn't
decode as `In` is reported as `Runtime.InvalidEvent`, with the position where decoding failed.

Other pieces:

- `lambda.ok(value)` wraps the result of a handler that can't fail.
- `lambda.fail_init(e)` reports a failure in `main`'s set-up code before `run` is called.
- `lambda.Context` has the request ID, deadline, invoked function ARN, X-Ray trace ID, client
  context, Cognito identity, and the function's name, version, memory size, log group and region.
  `ctx.remaining()` returns the time left before the timeout.

Synchronous and asynchronous invocations arrive the same way, so the same handler serves both.
For an async invocation Lambda ignores the result.

## Event types

**S3:** `lambda.s3.Event` holds a list of `records`. S3 URL-encodes object keys in notifications,
so use `record.key()` for the actual key: `my+photo%2B1.jpg` decodes to `my photo+1.jpg`. Records
also have `bucket()`, `is_created()`, `is_removed()`, and `s3.object.size`, `e_tag`, `version_id`
and `sequencer`.

**HTTP:** `lambda.http.Request` covers both API Gateway payload formats: 1.0 (REST APIs) and 2.0
(HTTP APIs and function URLs).

- Request accessors: `header(name)` (ignores case), `query_param`, `path_param`, `cookie`,
  `text()` and `json<T>()`. Base64 bodies are decoded.
- Responses: `Response.text`, `Response.json`, `Response.bytes` and `Response.new`, plus
  `with_header` and `with_cookie`.
- `serve` replies in the request's format. Bodies that aren't valid UTF-8 are sent base64-encoded.
- The unconverted payloads are `http.V1Request` and `http.V2Request`.

**Async destinations:** `lambda.InvocationRecord` is the record Lambda sends to a function set as
an [async invocation destination]. It has `succeeded()`, `request<T>()` for the original event,
`response<T>()` for the result, and `error()`.

## Testing handlers

`lambda.Runtime.Memory` replaces the Runtime API in tests:

1. Queue payloads with `RuntimeCtrl.invoke`.
2. Call `run` exactly as `main` does. It returns once the queue is empty.
3. Check `RuntimeCtrl.outcomes()`.

```blood
test "greets by name" {
    provide { lambda.Runtime.Memory, std.sys.Stdio.Null } {
        lambda.RuntimeCtrl.invoke(r#"{"name":"Ada"}"#)
        lambda.RuntimeCtrl.invoke(r#"{"name":""}"#)
        lambda.run { g: Greeting, ctx => try greet(g, ctx) }?
        let out = lambda.RuntimeCtrl.outcomes()
        assert out[0].text() == .Some(r#"{"message":"Hello, Ada from test"}"#)
        assert out[1].report() is .Some(r) && r.error_type == "GreetError.EmptyName"
    }
}
```

`RuntimeCtrl.invoke` attaches a context from `Context.test`. To control the context, build an
`Invocation` and queue it with `RuntimeCtrl.push`.

## Not done yet

- AWS service clients such as S3 `GetObject` or `lambda:Invoke`. These need SigV4 signing and
  HTTPS, and Blood's TLS hasn't been audited.
- Response streaming and the Extensions API.
- Setting `_X_AMZN_TRACE_ID`: `std.sys.Env` can't set environment variables. Use `ctx.trace_id`.
- Connection reuse: each Runtime API call opens a new loopback connection, two per invocation.

[Runtime API]: https://docs.aws.amazon.com/lambda/latest/dg/runtimes-api.html
[async invocation destination]: https://docs.aws.amazon.com/lambda/latest/dg/invocation-async-retain-records.html
