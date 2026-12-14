
## Native libraries

The TV client also ships native libraries that the package managers above do not list.

| Library | License | Source |
|---|---|---|
| libmpv and FFmpeg (Windows) | LGPL or GPL, depending on the upstream build options | https://github.com/media-kit/libmpv-win32-video-build |
| mimalloc (Linux) | MIT | https://github.com/microsoft/mimalloc |
| ANGLE (Windows) | BSD-3-Clause | https://github.com/google/angle |
| SQLite | Public domain | https://sqlite.org |
| Extism, with the Wasmtime runtime it embeds | BSD-3-Clause, and Apache-2.0 WITH LLVM-exception | https://github.com/extism/extism |
| Extism JavaScript PDK and the QuickJS engine, compiled into the extensions | BSD-3-Clause and MIT | https://github.com/extism/js-pdk |

On Linux, libmpv and FFmpeg come from the distribution and are not part of the package.
