# Isolation, limits and lifecycle

## Isolation

- Each extension has its own WebAssembly instance, hosted by the core with [Extism](https://extism.org).
- The module gets no directory, no environment variable and no socket. It reaches the outside only through the [host functions](api.md) of its permissions.
- The core checks every answer before using it.

## Limits

| Limit | Value |
|---|---|
| Duration of a call | 30 seconds |
| Memory of an extension | 64 MiB |
| HTTP requests in one call | 10 |
| Duration of one request | 10 seconds, and it ends before the call does |
| Size of one response | 4 MiB |
| Size of one request | 8 KiB |
| Messages written to the log in one call | 100 |
| Size of one message | 4 KiB |

These limits cannot be configured, and reaching one of the last six does not stop the extension. A request beyond one of the four limits on requests gets an `error` in its response. A longer message is cut, and the messages beyond the number are dropped.

Calls to one extension run one at a time. A slow call delays those that follow, including the ones a user is waiting for.

## Lifecycle

1. **Start.** The core reads the `*.offx` files of the `extensions` folder beside its executable, in the order of their names. `Extensions:Directory` points it at another folder.
2. **Selection.** A package whose `types` lacks `source` is ignored, as is a second package with the same `id`.
3. **Loading.** The core checks the manifest, links the granted functions, then checks that the three functions of a content source are exported. A package that fails is logged and left out; the core starts without it.
4. **Calls.** The core calls the functions to fill the library and to answer its clients.
5. **Stop.** The extension is unloaded when it crashes or exceeds a limit, and when the core stops.

The folder is read at start only. To update an extension, replace its file and restart the core. To remove it, delete the file and restart: the films already listed stay in the library, marked unavailable.

## Errors

| What happens | Effect | Error of the control API |
|---|---|---|
| The extension throws an error | The call fails, the extension stays loaded | `sourceFailed`, HTTP 502 |
| The answer does not follow the contract | The answer is rejected, the extension stays loaded | `sourceInvalid`, HTTP 502 |
| The extension calls `Var.set` | The call fails once it returns, the extension stays loaded | `sourceFailed`, HTTP 502 |
| A crash of the module, such as a too deep recursion | The extension is stopped | `sourceStopped`, HTTP 503 |
| A call lasts too long or memory runs out | The extension is stopped | `sourceStopped`, HTTP 503 |

A stopped extension answers nothing until the core restarts. The core and the other extensions keep running.

## Debugging

There is no development mode or debugger yet.

- Read the log of the core. It names the extension and the function: `Extension org.example.commons-videos failed in source_items` or `was stopped in`.
- Call the extension through the control API, as in the [tutorial](tutorial.md). The message of a thrown error is in the `detail` of the answer, with the functions it went through. The line numbers point into the bundled file, `dist/index.js`, one line below the statement.
- What `console` writes is in the log too, after the id of the extension: `Extension org.example.commons-videos: ...`. `console.log` and `console.info` are written as information, `console.warn` as a warning and `console.error` as an error. `console.debug` and `console.trace` show only when the log level of the core is lowered, for instance with `--Logging:LogLevel:Offscreen.Extensions=Trace`. A message is written on one line.
- To start from an empty library, give the core a new `DataDir`.
