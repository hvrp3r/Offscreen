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

Both list the servers [announced on the network](control-api.md#discovery), and accept a typed address. An address may omit the scheme and the port: `192.168.1.10` means `https://192.168.1.10:8421`, and `localhost` means `http://localhost:8420`. It is saved only once `GET /api/v1/health` answers there. A server on another machine is then [paired](#pairing-a-device).

The saved address does not follow the server: after it changes, choose the server again. The pairing is kept.

## This computer

The installers put the client in `tv/` and the core in `core/`. The client:

1. uses the core that already answers on `http://localhost:8420`, if any, and leaves it running on exit;
2. otherwise starts the bundled core without a window, listening on loopback only, and waits until it is healthy;
3. stops the core it started when it exits.

The client holds the standard input of the core it starts, and the core stops when that input closes. The system closes it when the client ends, even after a crash, so no core is left behind.

Without a bundled core, as when the client runs from a build directory, only the first step applies: start the core by hand.

## Server only

A core listens on loopback by default, in plain HTTP. Sharing it on the network is an explicit choice, which adds HTTPS on every interface:

| System | Command |
|---|---|
| Linux package | `offscreen-core --Server:Listen=Network` |
| Windows installer | **Offscreen Server** in the Start menu |
| Core archive | `./offscreen-core --Server:Listen=Network`, from the extracted folder |
| Sources | `dotnet run --project core/src/Offscreen.Host -- --Server:Listen=Network` |

| Setting | Environment variable | Default |
|---|---|---|
| `Server:Listen` (`Loopback` or `Network`) | `OFFSCREEN_SERVER__LISTEN` | `Loopback` |
| `Server:Port`, HTTP on loopback | `OFFSCREEN_SERVER__PORT` | `8420` |
| `Server:SecurePort`, HTTPS on the network | `OFFSCREEN_SERVER__SECUREPORT` | `8421` |
| `Server:Name`, shown to clients | `OFFSCREEN_SERVER__NAME` | name of the machine |
| `Server:WebAdmin`, the web page of a shared core | `OFFSCREEN_SERVER__WEBADMIN` | `true` |
| `Server:Discovery`, announcement on the network | `OFFSCREEN_SERVER__DISCOVERY` | `true` |
| `DataDir` | `OFFSCREEN_DATADIR` | `offscreen` in the local application data of the user |

In the firewall of the server, allow incoming TCP connections on `8421` and, for the announcement, UDP on `5353`. Never expose port `8420`. Check from another machine with `https://<server>:8421/api/v1/health`.

To share the library of a machine that also has the TV client, either turn on **Allow other devices** in the client (below), or start the server before the client and choose **This computer**: the client uses the running core.

## Pairing a device

A device on another machine can only read the health of the server and pair with it. Everything else, the library included, is refused (`401`) until it is paired. A paired device browses, streams and manages sources. Managing the paired devices stays on the server.

### From the TV

On the TV client that runs the core, open **Settings**, then **Devices**:

1. **Allow other devices** restarts the core so that it is shared. This is off by default, and the server stops with the TV client.
2. **Pair a device** shows a six-digit code and a QR code.
3. Type the code on the other device, or scan the QR code with a phone that has the mobile app.

The same screen lists the paired devices and revokes them. Windows asks to allow the core through the firewall the first time, for the kind of network the machine is on. If devices cannot connect, allow `offscreen-core` in the Windows Firewall settings: a refused or ignored question leaves a blocking rule behind.

### Pairing a server without a screen

A shared core serves a page at `https://<server>:8421/`.

The browser warns that the certificate is not trusted: the server signs it itself, as no authority can vouch for a machine of a local network. Accept the warning, and compare the security code of the page with the one in the certificate details (first 16 digits of the SHA-256 fingerprint) if the network is not trusted.

The first visit chooses the administration password. This is only possible during the 15 minutes that follow the start of the core: after that, restart it. So set it right after the installation. The page then shows the code and QR code to pair a device, lists the paired devices and revokes them. To reset a forgotten password, delete `admin.password` in the data directory and restart the core.

The TV client turns this page off for the core it starts, which is managed from its own screens.

### What protects the pairing

- A code works once, for two minutes, and five wrong guesses cancel it.
- Each device gets its own token of 256 random bits. The server stores its hash; revoking the device deletes it.
- The client pins the certificate of the server: it sends nothing to a server that presents another one. The QR code carries its fingerprint. When the code is typed, compare the **security code** shown by the client with the one of the server: that is what rules out a machine in the middle.
- If a server presents a new certificate, the client says so and asks to pair again.
- The client keeps its token in its preferences, readable by whoever can read the files of its user.

### Trust in the local machine

A caller on the machine of the core needs no token. It must name the server `localhost` or by IP address, and requests from a web page of another origin are refused, so that a site opened in a browser cannot reach the core. A reverse proxy or a tunnel that runs on the same machine makes its callers look local: do not put one in front of the core.
