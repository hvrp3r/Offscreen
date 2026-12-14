# Publishing

There is no catalog and no installation from the interface yet. A package reaches people in one of two ways.

## Share the file

Publish the `.offx` file, for instance on the releases page of your repository, with its checksum, its license, the permissions it requests and the hosts it contacts.

To install it, the person running the core:

1. Copies the file into the `extensions` folder beside the core executable.
2. Adds the grant for its id to the `appsettings.json` beside the executable, as shown in [Permissions](package.md).
3. Restarts the core, from its own folder so that it reads that file.

Packages are not signed. Whoever can write in the `extensions` folder can replace a package and use its grants, so a package should only come from a source its user trusts.

To release an update, raise `version` and keep the same `id`. The core does not compare versions: the new file replaces the old one.

## Contribute it to Offscreen

An extension of the repository is built with the packages of Offscreen and shipped with the core. Open an issue first, then follow [the contribution guide](https://github.com/hvrp3r/Offscreen/blob/main/CONTRIBUTING.md). A pull request brings:

- The folder `extensions/<name>`, with its `package-lock.json` and a README that says where the content comes from and why it may be shown.
- Tests in `core/tests/Offscreen.Extensions.Tests` that answer in place of the services it calls, since tests never reach the network.
- Its default grant in the `appsettings.json` of the core, if it needs one.
- Dependencies whose licenses are compatible with AGPL-3.0.

Only content that may legally be shown is accepted.
