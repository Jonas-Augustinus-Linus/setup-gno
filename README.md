# setup-gno

A GitHub Action that installs a [Gno](https://github.com/gnolang/gno) release: the binaries you ask for, each checked against the release's `CHECKSUMS.txt`, and `GNOROOT` for the tools that need it. It also turns the errors that `gno lint` and `gno test` print into annotations on your pull requests.

This is a community action. The gno.land team neither makes nor endorses it.

## Usage

Put an empty file named `gnowork.toml` at the root of your repository, and save this as `.github/workflows/gno.yml`:

```yaml
name: Gno
on: [push, pull_request]
jobs:
  gno:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
      - uses: Jonas-Augustinus-Linus/setup-gno@v1
        with:
          version: v1.10.0
      - run: |
          gno fmt -diff ./...
          gno lint ./...
          gno test -v ./...
```

The empty `gnowork.toml` makes the repository one Gno [workspace](https://docs.gno.land/resources/configuring-gno-projects), so gno can run from the root. Without it, gno has to run inside each package's directory. Its errors then cannot be placed on lines. And when a package imports another package from the same repository, or a test imports its own package (a filetest, or a `_test.gno` file in package `<name>_test`), gno fetches that package from the chain, which fails until it is deployed.

Pin `version` to the release that the chain you deploy to runs, and move the pin when the chain upgrades. gno.land mainnet moved to v1.10.0 on 26 December 2026, and its [upgrade ledger](https://github.com/gnolang/gno/blob/chain/mainnet/misc/deployments/mainnet.gno.land/UPGRADES.md) lists every release it has run. Onyx, the testnet, runs each release first as a release candidate built from the same commit, so v1.10.0-rc.1 is the same code as v1.10.0. Its [ledger](https://github.com/gnolang/gno/blob/chain/mainnet/misc/deployments/onyx.gno.land/UPGRADES.md) lists those.

Releases change what the chain accepts. For example, from v1.9.0 on, gno refuses a builtin name such as `len` used as a parameter or range variable (`func F(len int)`), which v1.8.1 accepted, and `cur` declared anywhere other than as the first parameter of a crossing function. Linting with the chain's release catches this before you deploy.

## Inputs

| Input | Default | Description |
|---|---|---|
| `version` | `latest` | A release tag such as `v1.10.0`, or `latest` for the newest release that is not a prerelease. |
| `tools` | `gno` | Any of `gno`, `gnokey`, `gnodev`, `gnoland`, `gnoweb`, separated by spaces or commas. |
| `token` | `github.token` | Used only to look up `latest` through the GitHub API. |

## Outputs

| Output | Description |
|---|---|
| `version` | The release that was installed, such as `v1.10.0`. |
| `path` | The directory holding the binaries. It is also added to `PATH`. |
| `gnoroot` | The `GNOROOT` set for later steps, or empty when no installed tool needs one. |

## Annotations

The action registers a problem matcher. Each error that gno prints becomes an annotation:

| Owner | Matches | Example of what gno prints |
|---|---|---|
| `gno` | errors with a file, line and column | `realm/app.gno:12:3: undefined: votes (code=gnoTypeCheckError)` |
| `gno-pkgpath` | errors located by package path, such as the realm rules | `gno.land/r/you/app:gno.land/r/you/app/app.gno:4:2: builtin identifiers cannot be shadowed: len (code=gnoUnknownError)` |
| `gno-test` | failed tests | `--- FAIL: TestVote (0.00s)` |
| `gno-other` | other errors, such as an import gno cannot find | `gno.land/r/you/app:0: open .../pkg/mod/gno.land/p/you/lib: no such file or directory (code=gnoUnknownError)` |

GitHub places an annotation on a line only when the file it names exists at that path from the repository root. Run gno from the root, as above, and errors that name a file, such as type errors, land on their lines. Errors located by package path name a file such as `gno.land/r/you/app/app.gno`, which is not a path in your repository. Those, like the other annotations, appear in the run summary, with the location in the message.

To turn one off, run `echo "::remove-matcher owner=gno::"` in a step, with the owner you want to remove.

## What it downloads

Everything comes from the [gnolang/gno releases](https://github.com/gnolang/gno/releases):

- `CHECKSUMS.txt`, and one `<tool>_<os>_<arch>` binary per tool. If a binary does not match its checksum, the step fails. This catches a corrupted download, not a release whose files were replaced. To catch that as well, commit the hash you expect, the `CHECKSUMS.txt` entry for your runner's OS and architecture, and check it first in your gno step: `echo "<sha256>  $(command -v gno)" | sha256sum -c -`.
- For `gno`, `gnodev` and `gnoland`, the release's source archive, which becomes `GNOROOT`. gno reads the standard libraries from it, gnodev also reads the examples, and gnoland reads it only with `-lazy`. GitHub generates this archive, so the release publishes no checksum for it.

`gno lint` and `gno test` download the on-chain packages your code imports from the chain named in their path, such as `gno.land/...` from `https://rpc.gno.land`. They keep them in gno's module cache, which is `~/.config/gno/pkg/mod` on Linux (`gno env` shows `GNOHOME`). So if that chain's RPC is down, lint and test fail for code that imports its packages.

The action runs on Linux and macOS runners, x64 or ARM64. On Linux x64 the release binaries need glibc 2.34 or newer (Ubuntu 22.04+, Debian 12+, RHEL 9+; not Alpine). The Linux ARM64 binaries are statically linked. On self-hosted runners, the tool cache keeps each verified install for later jobs.

## License

[MIT](LICENSE)
