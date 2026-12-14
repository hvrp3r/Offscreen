# Deployment modes

> Status: draft.

The core and the clients talk over HTTP, so the same binaries serve every setup.

| Mode | What runs on the machine | Choice made in the client |
|---|---|---|
| All-in-one | TV client and core | This computer |
| Client only | TV client or mobile app | A server on the network |
| Server only | Core | None, there is no client |

## Choice made in the client

The TV client asks at first launch and keeps the answer. It can be changed from the settings, and from the error screen shown when no core answers. The mobile app cannot run a core, so it only asks for the address of a server.

An address may omit the scheme and the port: `192.168.1.10` means `http://192.168.1.10:8420`. It is saved only once `GET /api/v1/health` answers there.

## This computer

The installers put the client in `tv/` and the core in `core/`. The client:

1. uses the core that already answers on `http://localhost:8420`, if any, and leaves it running on exit;
2. otherwise starts the bundled core without a window, listening on loopback only, and waits until it is healthy;
3. stops the core it started when it exits.

The client holds the standard input of the core it starts, and the core stops when that input closes. The system closes it when the client ends, even after a crash, so no core is left behind.

Without a bundled core, as when the client runs from a build directory, only the first step applies: start the core by hand.

## Server only

A core listens on loopback by default. Sharing it on the network is an explicit choice:

| System | Command |
|---|---|
| Linux package | `offscreen-core --Server:Listen=Network` |
| Windows installer | **Offscreen Server** in the Start menu |
| Core archive | `./offscreen-core --Server:Listen=Network`, from the extracted folder |
| Sources | `dotnet run --project core/src/Offscreen.Host -- --Server:Listen=Network` |

| Setting | Environment variable | Default |
|---|---|---|
| `Server:Listen` (`Loopback` or `Network`) | `OFFSCREEN_SERVER__LISTEN` | `Loopback` |
| `Server:Port` | `OFFSCREEN_SERVER__PORT` | `8420` |
| `DataDir` | `OFFSCREEN_DATADIR` | `offscreen` in the local application data of the user |

Allow incoming TCP connections on the port in the firewall of the server. Check from another machine with `http://<server>:8420/api/v1/health`.

To share the library of a machine that also has the TV client, start the server before the client and choose **This computer**: the client uses the running core.

## Limits until devices can be paired

The API has no authentication and no TLS yet. Share a core on a trusted network only.

A caller on another machine can browse the library and list the sources. It is refused (`403`) when it tries to:

- add, remove or scan a source;
- test a source or list the shares of a server;
- stream a file.

The health response tells a client which side it is on (`"local": true` or `false`), so that it hides what would be refused and says why.

Manage the sources of a headless server from the machine itself, through the [control API](control-api.md):

```bash
curl -H "Content-Type: application/json" -d '{"name":"Films","kind":"local","uri":"/srv/films"}' http://localhost:8420/api/v1/sources
curl -X POST http://localhost:8420/api/v1/sources/1/scan
```
