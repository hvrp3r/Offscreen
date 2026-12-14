# API

The core calls functions that the extension exports, and the extension calls functions that the core provides. Both ways, data is JSON.

## Exported functions

An exported function reads its input with `Host.inputString()` and writes its answer with `Host.outputString()`. In TypeScript, list it in `src/interface.d.ts` and assign it to `module.exports`.

A content source exports these three:

| Function | Input | Answer |
|---|---|---|
| `source_collections` | `{}` | `{"collections": [...]}` |
| `source_items` | `{"collectionId", "cursor"}` | `{"items": [...], "nextCursor"}` |
| `source_resolve` | `{"itemId"}` | `{"url", "mimeType"}` |

To report a failure, throw an error. The core passes the message on and keeps the extension loaded.

### Collections

| Field | Type | |
|---|---|---|
| `id` | text | Required |
| `title` | text | Required |
| `description` | text | Optional |

A collection without an `id` or a `title` is left out.

### Items

| Field | Type | |
|---|---|---|
| `id` | text | Required. Unique within the source and stable over time |
| `title` | text | Required |
| `license` | `{"name", "url"}` | Required. The `url` is an `https` address |
| `year` | whole number | Optional |
| `durationSeconds` | whole number | Optional |
| `credit` | text | Optional, the person or group to attribute |
| `overview` | text | Optional. Returned by the content API, not kept in the library |
| `posterUrl` | address on a manifest host | Optional |
| `pageUrl` | address on a manifest host | Optional, the page of the film |

An item without an `id`, a title or a valid license is left out. A poster or page address outside the manifest hosts is removed from its item. A value of the wrong type, such as `"year": "2008"`, makes the whole answer invalid.

Keep identifiers short and without `/`, because they appear in the addresses of the control API.

`cursor` is absent for the first page. Set `nextCursor` to any text you can read back to ask for another page, and leave it out on the last page.

### Playing a film

`source_resolve` returns the address of the video and, optionally, its media type. The address must be an `https` address on a manifest host, or the call fails. The player then fetches the video itself, without any header of the extension.

The identifier comes from a client of the core, so check it before using it in a request.

## Films in the library

The core reads the sources to fill its library:

- When it starts, then once a day. After a failure, it tries again 15 minutes later.
- Every collection, one page of each in turn, with one second between pages.
- Up to 500 films per source, set by `Extensions:EntriesPerSource`, and 200 pages per reading.

Each item becomes a film of the library, known by the extension id and the item id. A film that the source no longer lists is removed after seven days. `--Extensions:Index=false` turns this reading off.

## Host functions

### `http_get`

Provided by the `network` permission, in the `extism:host/user` namespace. Declare it in `src/interface.d.ts`:

```ts
declare module "extism:host" {
  interface user {
    http_get(ptr: I64): I64;
  }
}
```

It receives the memory offset of a request and returns the offset of the response:

| | JSON |
|---|---|
| Request | `{"url": "https://..."}`, 8 KiB at most |
| Response | `{"status": 200, "body": "..."}` |
| Failure | `{"status": 0, "error": "..."}` |

The [tutorial](tutorial.md) shows the code that calls it.

- `GET` only, without headers or cookies chosen by the extension. The core sends `User-Agent: Offscreen/<version>`.
- The response headers are not given. The body is read as UTF-8 text, so binary content cannot be fetched.
- A status such as 404 or 500 is a response, not a failure.
- At most five redirects are followed, and each target must be a manifest host.
- A name that resolves to a loopback, private, link-local or reserved address is refused, and the proxy settings of the system are ignored.

## JavaScript runtime

The module runs JavaScript on QuickJS, through the [Extism JavaScript PDK](https://github.com/extism/js-pdk). It is neither Node nor a browser.

- The standard objects of the language are available, as well as `URL`, `URLSearchParams`, `TextEncoder` and `Buffer`.
- `require`, `process`, `setTimeout` and `Intl` are not. Bundle your dependencies with esbuild, and check that they need none of these.
- There is no event loop. Promise callbacks run after the exported function returns and before the call ends, but an error thrown in one is lost and the call succeeds. Keep the exported functions synchronous.
- What `console` writes goes to the log of the core. See [Debugging](runtime.md).
- `Config.get` returns nothing: the core passes no setting.
- `fetch` and `Http.request` send nothing: they answer status 403, with a body that says why. Use `http_get` for requests.
- `Var.set` stores nothing, and the call that used it fails once it returns. The extension stays loaded.

Global variables keep their value from one call to the next while the extension stays loaded. They are lost when the core restarts, and there is no other storage.
