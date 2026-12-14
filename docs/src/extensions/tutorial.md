# Tutorial: a content source

This tutorial builds **Commons videos**, an extension that lists freely licensed videos of [Wikimedia Commons](https://commons.wikimedia.org) in the Offscreen library. It starts with one hard-coded film, then asks the Wikimedia API for more.

## What you need

- An x86-64 computer running Linux or Windows. The extension compilers are not provided for other systems.
- Git, the [.NET 10 SDK](https://dotnet.microsoft.com/download), [Node.js](https://nodejs.org) with npm, and Python 3.
- On Windows, the [Visual C++ Redistributable](https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist). Run the commands in Git Bash, which comes with Git.
- Internet access, for the compilers, the packages and Wikimedia Commons.

## 1. Get the repository

The repository holds the build script and the core that runs your extension.

```sh
git clone https://github.com/hvrp3r/Offscreen.git
cd Offscreen
```

Every command below runs from this folder.

## 2. Describe the extension

Each folder of `extensions/` that has a `manifest.json` is one extension.

```sh
mkdir -p extensions/commons-videos/src
```

Create `extensions/commons-videos/manifest.json`:

```json
{
  "$schema": "../../sdk/schemas/manifest.schema.json",
  "id": "org.example.commons-videos",
  "name": "Commons videos",
  "version": "1.0.0",
  "apiVersion": "^1.0",
  "author": "Your name",
  "description": "Freely licensed videos from Wikimedia Commons.",
  "license": "AGPL-3.0-or-later",
  "types": ["source"],
  "permissions": ["network"],
  "hosts": ["commons.wikimedia.org", "upload.wikimedia.org", "thumb.wikimedia.org"]
}
```

Use a domain you own in place of `org.example`. The `hosts` are the only places the extension may contact, and the only places its videos and posters may come from. See [Package and manifest](package.md) for every field.

## 3. Set up TypeScript

Create `extensions/commons-videos/package.json`:

```json
{
  "name": "offscreen-extension-commons-videos",
  "private": true,
  "license": "AGPL-3.0-or-later",
  "devDependencies": {
    "esbuild": "0.28.2",
    "typescript": "7.0.2"
  }
}
```

Create `extensions/commons-videos/tsconfig.json`:

```json
{
  "compilerOptions": {
    "target": "es2020",
    "module": "esnext",
    "moduleResolution": "bundler",
    "lib": ["es2020"],
    "types": [],
    "strict": true,
    "noEmit": true
  },
  "include": ["src"],
  "exclude": ["src/interface.d.ts"]
}
```

Install the packages. This writes `package-lock.json`, which the build script requires. npm may warn that it skipped the install script of esbuild; the build does not need it.

```sh
(cd extensions/commons-videos && npm install)
```

## 4. Write a first version

Create `src/interface.d.ts` in the extension folder. It tells the compiler which functions the module exports:

```ts
declare module "main" {
  export function source_collections(): I32;
  export function source_items(): I32;
  export function source_resolve(): I32;
}
```

Create `src/runtime.d.ts`, which gives TypeScript the parts of the runtime that the extension uses:

```ts
declare const Host: {
  inputString(): string;
  outputString(value: string): void;
};

declare const module: { exports: Record<string, () => void> };
```

Create `src/index.ts`:

```ts
const MOONWALK = {
  id: "moonwalk",
  title: "Apollo 11 moonwalk",
  license: { name: "Public domain", url: "https://creativecommons.org/publicdomain/mark/1.0/" },
  year: 1969,
  credit: "NASA",
};

const MOONWALK_FILE =
  "https://upload.wikimedia.org/wikipedia/commons/8/83/" +
  "Restored_Apollo_11_Moonwalk_-_Original_NASA_EVA_Mission_Video_-_Walking_on_the_Moon.webm";

function reply(value: unknown): void {
  Host.outputString(JSON.stringify(value));
}

function source_collections(): void {
  reply({ collections: [{ id: "space", title: "Space" }] });
}

function source_items(): void {
  reply({ items: [MOONWALK] });
}

function source_resolve(): void {
  reply({ url: MOONWALK_FILE, mimeType: "video/webm" });
}

module.exports = { source_collections, source_items, source_resolve };
```

A content source answers three questions: which collections it has, which films a collection holds, and where the video of a film is. Each function reads one JSON value and writes one. A film without a title or a license is not listed.

## 5. Build

```sh
scripts/extensions.sh build
```

The first run downloads the compilers into `extensions/.tools` and checks them. The script then type-checks, compiles and packages every extension. Yours is written to `extensions/commons-videos/dist/commons-videos.offx`.

## 6. Run it

Start a core with its own empty data folder, so that your library is left alone. Building the core copies the packages beside it.

```sh
dotnet run --project core/src/Offscreen.Host -- \
  --DataDir="$(mktemp -d)" \
  --Extensions:Index=false \
  --Extensions:Grants:org.example.commons-videos:0=network
```

The last line grants the `network` permission to your extension. Nothing is granted by default to an extension you wrote. If a core already uses port 8420 on this computer, add `--Server:Port=8499` and use that port below.

In a second terminal, call the extension through the core:

```sh
curl http://localhost:8420/api/v1/content/
curl http://localhost:8420/api/v1/content/org.example.commons-videos/collections
curl http://localhost:8420/api/v1/content/org.example.commons-videos/collections/space/items
curl http://localhost:8420/api/v1/content/org.example.commons-videos/items/moonwalk/media
```

The last command answers:

```json
{"url":"https://upload.wikimedia.org/wikipedia/commons/8/83/Restored_Apollo_11_Moonwalk_-_Original_NASA_EVA_Mission_Video_-_Walking_on_the_Moon.webm","mimeType":"video/webm"}
```

Stop the core with `Ctrl+C`.

## 7. Ask Wikimedia Commons

The sandbox has no network of its own. The core makes requests for the extension through a host function, `http_get`, which the `network` permission provides.

Add this block at the end of `src/interface.d.ts`:

```ts
declare module "extism:host" {
  interface user {
    http_get(ptr: I64): I64;
  }
}
```

Replace `src/runtime.d.ts`:

```ts
declare const Host: {
  inputString(): string;
  outputString(value: string): void;
  getFunctions(): { http_get(offset: number): number };
};

declare const Memory: {
  fromString(value: string): { offset: number };
  find(offset: number): { readString(): string };
};

declare const module: { exports: Record<string, () => void> };
```

Create `src/http.ts`. The function takes and returns JSON placed in the memory of the extension:

```ts
interface HostResponse {
  status?: number;
  body?: string;
  error?: string;
}

export function getJson<T>(url: string): T {
  const request = Memory.fromString(JSON.stringify({ url }));
  const offset = Host.getFunctions().http_get(request.offset);
  const response: HostResponse = JSON.parse(Memory.find(offset).readString());
  if (response.error !== undefined) {
    throw new Error(`Wikimedia Commons cannot be reached: ${response.error}`);
  }
  if (response.status !== 200 || response.body === undefined) {
    throw new Error(`Wikimedia Commons answered HTTP ${response.status}.`);
  }
  return JSON.parse(response.body);
}
```

Replace `src/index.ts`:

```ts
import { getJson } from "./http";

const API = "https://commons.wikimedia.org/w/api.php?action=query&format=json&formatversion=2";
const DETAILS =
  "&prop=imageinfo&iiprop=url%7Cmime%7Csize%7Cextmetadata&iiurlwidth=480" +
  "&iiextmetadatafilter=LicenseShortName%7CLicenseUrl%7CArtist%7CObjectName";
const PAGE_SIZE = 20;
const LAST_OFFSET = 80;

const COLLECTIONS = [
  { id: "apollo", title: "Apollo program", search: "Apollo 11" },
  { id: "aurora", title: "Auroras", search: "aurora borealis" },
];

interface Page {
  pageid: number;
  title: string;
  imageinfo?: {
    url: string;
    mime: string;
    duration?: number;
    thumburl?: string;
    descriptionurl?: string;
    extmetadata?: Record<string, { value: string } | undefined>;
  }[];
}

interface Answer {
  continue?: { gsroffset?: number };
  query?: { pages: Page[] };
}

function reply(value: unknown): void {
  Host.outputString(JSON.stringify(value));
}

function plainText(html: string | undefined) {
  return html?.replace(/<[^>]*>/g, " ").replace(/\s+/g, " ").trim() || undefined;
}

function license(metadata: Record<string, { value: string } | undefined> | undefined) {
  const name = plainText(metadata?.LicenseShortName?.value);
  if (name === "Public domain") {
    return { name, url: "https://creativecommons.org/publicdomain/mark/1.0/" };
  }
  const url = metadata?.LicenseUrl?.value.replace(/^http:/, "https:");
  return name && url && /^(CC0|CC BY(-SA)?( |$))/.test(name) ? { name, url } : undefined;
}

function toItem(page: Page) {
  const file = page.imageinfo?.[0];
  const terms = license(file?.extmetadata);
  if (!file || file.mime !== "video/webm" || !terms) {
    return undefined;
  }
  return {
    id: String(page.pageid),
    title: plainText(file.extmetadata?.ObjectName?.value) ?? page.title,
    license: terms,
    credit: plainText(file.extmetadata?.Artist?.value),
    durationSeconds: file.duration === undefined ? undefined : Math.round(file.duration),
    posterUrl: file.thumburl,
    pageUrl: file.descriptionurl,
  };
}

function source_collections(): void {
  reply({ collections: COLLECTIONS });
}

function source_items(): void {
  const { collectionId, cursor } = JSON.parse(Host.inputString());
  const collection = COLLECTIONS.find((candidate) => candidate.id === collectionId);
  if (!collection) {
    throw new Error("Unknown collection.");
  }
  const offset = cursor === undefined ? 0 : Number(cursor);
  if (!Number.isInteger(offset) || offset < 0 || offset > LAST_OFFSET) {
    throw new Error("Unknown page.");
  }

  const search = encodeURIComponent(`filetype:video ${collection.search}`);
  const answer = getJson<Answer>(
    `${API}&generator=search&gsrnamespace=6&gsrlimit=${PAGE_SIZE}` +
      `&gsroffset=${offset}&gsrsearch=${search}${DETAILS}`,
  );
  const next = answer.continue?.gsroffset;
  reply({
    items: (answer.query?.pages ?? []).map(toItem).filter(Boolean),
    nextCursor: next !== undefined && next <= LAST_OFFSET ? String(next) : undefined,
  });
}

function source_resolve(): void {
  const { itemId } = JSON.parse(Host.inputString());
  if (typeof itemId !== "string" || !/^[0-9]{1,12}$/.test(itemId)) {
    throw new Error("Unknown video.");
  }
  const page = getJson<Answer>(`${API}&pageids=${itemId}${DETAILS}`).query?.pages[0];
  if (!page || !toItem(page)) {
    throw new Error("This video is not part of the catalog.");
  }
  reply({ url: page.imageinfo![0].url, mimeType: "video/webm" });
}

module.exports = { source_collections, source_items, source_resolve };
```

Points to copy in your own extensions:

- **Licenses.** Only public domain, CC0, CC BY and CC BY-SA videos are listed. List what may legally be shown, and nothing else.
- **Types.** The core expects whole numbers for `year` and `durationSeconds`, hence `Math.round`.
- **Pages.** `nextCursor` asks for one more page and `cursor` receives it. The search stops after five pages.
- **Caller input.** `source_resolve` receives an identifier from a client, so it checks the identifier and the license again.
- **Synchronous code.** The exported functions do not use `async`: `http_get` answers directly, and an error thrown after a function has returned never reaches the core.

Build and start the core again:

```sh
scripts/extensions.sh build
dotnet run --project core/src/Offscreen.Host -- \
  --DataDir="$(mktemp -d)" \
  --Extensions:Grants:org.example.commons-videos:0=network
```

## 8. See the films in the library

Without `--Extensions:Index=false`, the core reads every collection when it starts and adds the films to its library, one page per second. After a few seconds, your films are in the answer to:

```sh
curl http://localhost:8420/api/v1/library/movies
```

A TV client connected to this core shows them with the other films, and plays them from Wikimedia Commons.

## When it does not work

The core logs why a package is left out, and keeps running.

| Log or answer | Cause |
|---|---|
| `needs the network permission` | The grant is missing from the command line, or `permissions` lacks `network` |
| `The manifest is not valid JSON.` | A syntax error, or a byte order mark at the start of the file |
| `is not a manifest field` | A misspelled or unsupported field |
| `is not a new content source` | `types` lacks `source`, or another package has the same `id` |
| `is not a content source` | One of the three functions is not exported |
| `sourceFailed` with `not an allowed host` | A request to a host that the manifest does not list |
| `sourceInvalid` | An answer that does not follow the contract, such as a year written as text |
| `sourceStopped` | The extension crashed or exceeded a limit. Restart the core |

The core does not show what an extension writes with `console.log`. To inspect a value, throw an error that contains it: the message comes back in the answer of the core. See [Debugging](runtime.md) for more.
