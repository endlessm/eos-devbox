# Endless OS dev box: one Debian distrobox with the developer tools that
# only ship as vendor .debs. Layers go from least to most often changed,
# one per vendor app, so devices pull only what changed. Don't squash.
FROM docker.io/library/debian:trixie

ARG DEBIAN_FRONTEND=noninteractive

# Distrobox dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
      bc bsdutils bzip2 ca-certificates coreutils curl diffutils findutils \
      gpg hostname iputils-ping less locales lsof man-db mount passwd pigz \
      pinentry-gnome3 procps rsync ssh sudo time tree unzip util-linux \
      wget xauth zip fontconfig \
    && rm -rf /var/lib/apt/lists/*

# The box shares the user's home with the host, so its fontconfig cache
# would land in ~/.cache/fontconfig, where Flatpak apps read it as a
# listing of the host's fonts and lose all but DejaVu. Keep the box's
# cache separate, and give the box the host's fonts.
RUN sed -i \
      -e 's|<cachedir prefix="xdg">fontconfig</cachedir>|<cachedir prefix="xdg">eos-devbox/fontconfig</cachedir>|' \
      -e '\|<cachedir>~/.fontconfig</cachedir>|d' \
      /etc/fonts/fonts.conf \
    && grep -q 'eos-devbox/fontconfig' /etc/fonts/fonts.conf
COPY fontconfig/09-eos-devbox-host-fonts.conf /etc/fonts/conf.d/

# Toolchains: C, Python, Node
RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential git nodejs npm python3 python3-pip python3-venv \
    && rm -rf /var/lib/apt/lists/*
COPY --from=ghcr.io/astral-sh/uv:latest /uv /uvx /usr/local/bin/

# Command-line tools coding agents such as Claude Code reach for
RUN apt-get update && apt-get install -y --no-install-recommends \
      file git-lfs jq poppler-utils ripgrep shellcheck wl-clipboard xclip \
      zstd \
    && rm -rf /var/lib/apt/lists/*

# host-spawn runs commands on the host. xdg-open uses it so apps in the box
# can open the host's browser, such as for sign-in. host-spawn runs in the
# current directory, so start from one that exists on the host.
RUN curl -fsSL -o /usr/local/bin/host-spawn \
      https://github.com/1player/host-spawn/releases/download/v1.6.2/host-spawn-x86_64 \
    && echo '077bc09a087292447ba17cfe2156a93f71bf56c4c6be8e38d3abe65c1240f34c  /usr/local/bin/host-spawn' \
      | sha256sum -c - \
    && chmod 0755 /usr/local/bin/host-spawn \
    && printf '%s\n' '#!/bin/sh' \
      '[ -d "/run/host$PWD" ] || cd "$HOME" || cd /' \
      'exec /usr/local/bin/host-spawn xdg-open "$@"' \
      > /usr/local/bin/xdg-open \
    && chmod +x /usr/local/bin/xdg-open

# Vendor apt repositories, so the box can update in place with apt
COPY apt/keyrings/ /usr/share/keyrings/
COPY apt/sources.list.d/ /etc/apt/sources.list.d/
# Stop the vendor packages adding duplicate copies of these repositories
RUN echo 'code code/add-microsoft-repo boolean false' | debconf-set-selections \
    && echo 'CLAUDE_DESKTOP_ADD_REPO="false"' > /etc/default/claude-desktop

RUN apt-get update && apt-get install -y --no-install-recommends gh \
    && rm -rf /var/lib/apt/lists/*

RUN apt-get update && apt-get install -y --no-install-recommends code \
    && rm -rf /var/lib/apt/lists/*

# Zed only ships as a tarball. It draws with Vulkan, so it needs Mesa's
# drivers in the box. Its updater rsyncs new releases over its own
# directory, so let the box's user write there. StartupWMClass lets the
# shell match Zed's window to its exported launcher.
ARG ZED_VERSION=1.33.0
ARG ZED_SHA256=6faf1458d6b77315b9db8d1e5d2ce8d38bf0b0ed31b70d546abc040760da3eba
RUN apt-get update && apt-get install -y --no-install-recommends \
      libvulkan1 mesa-vulkan-drivers \
    && rm -rf /var/lib/apt/lists/* \
    && curl -fsSL -o /tmp/zed.tar.gz \
      https://github.com/zed-industries/zed/releases/download/v${ZED_VERSION}/zed-linux-x86_64.tar.gz \
    && echo "${ZED_SHA256}  /tmp/zed.tar.gz" | sha256sum -c - \
    && tar -C /opt -xzf /tmp/zed.tar.gz \
    && rm /tmp/zed.tar.gz \
    && ln -s /opt/zed.app/bin/zed /usr/local/bin/zed \
    && cp /opt/zed.app/share/applications/dev.zed.Zed.desktop /usr/share/applications/ \
    && sed -i '/^\[Desktop Entry\]/a StartupWMClass=dev.zed.Zed' \
      /usr/share/applications/dev.zed.Zed.desktop \
    && cp -r /opt/zed.app/share/icons/hicolor /usr/share/icons/ \
    && chmod -R a+rwX /opt/zed.app

# With recommends: QEMU, OVMF and virtiofsd for Cowork
RUN apt-get update && apt-get install -y claude-desktop \
    && rm -rf /var/lib/apt/lists/*

# Claude Code installs into each user's home and updates itself there.
# Bundle one release so first login can install it offline.
ARG CLAUDE_CODE_VERSION=2.1.352
ARG CLAUDE_CODE_SHA256=8bc94a846d365351c589c3e249b3c15de0f4fa7b17e32b903ad137d9cfdfa2fa
RUN mkdir -p /usr/local/lib/claude-code \
    && curl -fsSL -o /usr/local/lib/claude-code/claude \
      https://downloads.claude.ai/claude-code-releases/${CLAUDE_CODE_VERSION}/linux-x64/claude \
    && echo "${CLAUDE_CODE_SHA256}  /usr/local/lib/claude-code/claude" | sha256sum -c - \
    && chmod 0755 /usr/local/lib/claude-code/claude \
    && echo "${CLAUDE_CODE_VERSION}" > /usr/local/lib/claude-code/VERSION
COPY eos-devbox-install-claude-code /usr/local/bin/

LABEL org.opencontainers.image.source=https://github.com/endlessm/eos-devbox
LABEL org.opencontainers.image.description="Endless OS dev box for distrobox"
# Launchers to export to the host after creating the box. They are listed
# by path so that each exported launcher keeps its own StartupWMClass.
LABEL org.endlessos.eos-devbox.exported-apps="\
/usr/share/applications/com.anthropic.Claude.desktop \
/usr/share/applications/com.microsoft.VSCode.desktop \
/usr/share/applications/com.microsoft.VSCode.UrlHandler.desktop \
/usr/share/applications/dev.zed.Zed.desktop"
