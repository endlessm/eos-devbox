# eos-devbox

A Debian container image for [distrobox](https://distrobox.it/) with the
developer tools that only ship as vendor `.deb` packages, for Endless OS
Creator Edition.

- **Base:** Debian stable (`debian:trixie`), with distrobox's dependencies
  preinstalled so first entry is quick.
- **Toolchains:** build-essential, git, Python 3 with pip and venv, Node.js
  with npm, and [uv](https://github.com/astral-sh/uv).
- **Agent tools:** command-line tools coding agents such as Claude Code use:
  ripgrep, jq, shellcheck, `file`, `pdftotext`, git-lfs, zstd, and clipboard
  tools for Wayland and X11.
- **Host integration:** [host-spawn](https://github.com/1player/host-spawn),
  with an `xdg-open` that uses it, so apps in the box open links, such as
  sign-in pages, in the host's browser.
- **Vendor apps,** each from its vendor's apt repository:
  - [GitHub CLI](https://cli.github.com/) (`gh`)
  - [Visual Studio Code](https://code.visualstudio.com/) (`code`)
  - [Claude Desktop](https://code.claude.com/docs/en/desktop-linux) (`claude-desktop`, beta)
- **[Zed](https://zed.dev/),** from its release tarball in `/opt/zed.app`, with
  Mesa's Vulkan drivers, which it needs to draw. Zed has no apt repository, so
  the Containerfile pins its version and checksum: bump `ZED_VERSION` and
  `ZED_SHA256` to update it. `/opt/zed.app` is writable so Zed's own updater
  can update it in each user's box between image builds.
- **[Claude Code](https://code.claude.com/),** one release from Anthropic's
  download site in `/usr/local/lib/claude-code`, pinned the same way by
  `CLAUDE_CODE_VERSION` and `CLAUDE_CODE_SHA256`. Claude Code runs from the
  user's home directory, not from there: `eos-devbox-install-claude-code`
  copies it to `~/.local/share/claude/versions` and links
  `~/.local/bin/claude`, as its own installer would but without a network.
  It updates itself from then on, so the pinned release only needs bumping
  now and then.

The vendor repositories stay configured in the image, so `sudo apt update &&
sudo apt upgrade` inside the box updates the apps. Their signing keys are
committed in [`apt/keyrings`](apt/keyrings) rather than fetched at build time:

| Key | Fingerprint |
|---|---|
| `microsoft.asc` | `BC52 8686 B50D 79E3 39D3 721C EB3E 94AD BE12 29CF` |
| `githubcli.gpg` | `2C61 0620 1985 B60E 6C7A C873 23F3 D4EA 7571 6059` |
| `claude-desktop.asc` | `31DD DE24 DDFA B679 F42D 7BD2 BAA9 29FF 1A7E CACE` |

## Image

CI builds the image on every push to `main` and weekly, and pushes it to
`ghcr.io/endlessm/eos-devbox` as `latest` and as a `YYYYMMDD` tag. Layers go
from least to most often changed, one per vendor app, so updated devices pull
only the layers that changed.

The image is public, so Endless OS systems can pull updates without
credentials. It includes third-party proprietary software (VS Code and
Claude Desktop) under their vendors' licences. To build it yourself:

```sh
podman build -f Containerfile -t eos-devbox .
```

## Using it

Endless OS preloads the image during the image build. At first login,
[`assemble/eos-devbox-setup`](assemble/eos-devbox-setup) creates the box from
[`assemble/distrobox.ini`](assemble/distrobox.ini), exports the launchers
listed in the image's `org.endlessos.eos-devbox.exported-apps` label
(Claude Desktop, VS Code and Zed) to the desktop, and runs
`eos-devbox-install-claude-code` to install Claude Code into the user's home
directory, unless they already have it.
