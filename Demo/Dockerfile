# The demo host App Review pairs with: herdr-core, sshd and `bleat`, on Fly.
# See Demo/README.md. Everything a paired device can reach is disposable:
# the home directory is rebuilt at every boot and holds no secret.
FROM debian:bookworm-slim

ARG BLEAT_VERSION=2.0.0

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      openssh-server ca-certificates curl python3 iptables util-linux procps \
      htop less vim-tiny git qrencode tini sudo e2fsprogs \
 && rm -rf /var/lib/apt/lists/*

# Both pinned, and checked against checksums by their installers. herdr-core
# is pinned because populate.sh reads its JSON; bump it after re-running
# populate.sh against the new version. Installed here, not at boot, and into
# /usr/local/bin: /home/demo is made fresh at every boot, with no network to
# reinstall from. Each script is fetched to a file first: piped into sh, a
# failed download is an empty script that exits 0.
ARG HC_VERSION=0.1.23
RUN curl -fsSL -o /tmp/install-hc.sh https://releases.herdr.dev/core/install.sh \
 && HC_VERSION=$HC_VERSION HC_INSTALL_DIR=/usr/local/bin sh /tmp/install-hc.sh \
 && curl -fsSL -o /tmp/install-bleat.sh \
      https://raw.githubusercontent.com/partofinc/bleat-apple/main/Scripts/install.sh \
 && BLEAT_VERSION=$BLEAT_VERSION BLEAT_INSTALL_DIR=/usr/local/bin sh /tmp/install-bleat.sh \
 && rm /tmp/install-hc.sh /tmp/install-bleat.sh \
 && [ "$(hc --version)" = "hc $HC_VERSION" ] \
 && [ "$(bleat --version)" = "$BLEAT_VERSION" ]

# Key-only logins, one account, no root. The pairing page runs as its own
# user, which demo cannot signal or inspect, and may run exactly one command
# as demo.
RUN useradd --create-home --shell /bin/bash demo \
 && passwd --lock demo \
 && useradd --system --home-dir /var/lib/pairpage --create-home --shell /usr/sbin/nologin pairpage \
 && echo 'pairpage ALL=(demo) NOPASSWD: /usr/local/bin/bleat pair *' > /etc/sudoers.d/pairpage \
 && chmod 440 /etc/sudoers.d/pairpage \
 && visudo -cf /etc/sudoers.d/pairpage \
 && mkdir -p /run/sshd
COPY sshd_config /etc/ssh/sshd_config
COPY limits.conf /etc/security/limits.d/demo.conf

COPY project /opt/demo/project
COPY entrypoint.sh populate.sh pair-server.py /opt/demo/
RUN chmod 755 /opt/demo/entrypoint.sh /opt/demo/populate.sh /opt/demo/pair-server.py

EXPOSE 22 8080
ENTRYPOINT ["/usr/bin/tini", "-s", "--", "/opt/demo/entrypoint.sh"]
