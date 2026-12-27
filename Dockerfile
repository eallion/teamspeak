# Debian bookworm-slim linux/amd64 manifest digest; updated weekly by .github/workflows/upstream.yml
ARG DEBIAN_DIGEST=sha256:89752e4ca018819124905ecbc6990f385c0e2aab3b7cf7ccb104d7ad3fc5ab5b

FROM debian:bookworm-slim@${DEBIAN_DIGEST} AS fetch

ARG TS3_VERSION=3.13.9
ARG TS3_SHA256=35049b080d23b001d32079eff0be1404f2d9784fbc7457887422ec134c095d5a

RUN apt-get update \
 && apt-get install -y --no-install-recommends bzip2 ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/ts3server

RUN curl -fsSL -o /tmp/ts3.tar.bz2 \
      "https://files.teamspeak-services.com/releases/server/${TS3_VERSION}/teamspeak3-server_linux_amd64-${TS3_VERSION}.tar.bz2" \
 && echo "${TS3_SHA256}  /tmp/ts3.tar.bz2" | sha256sum -c - \
 && tar -xjf /tmp/ts3.tar.bz2 --strip-components=1 \
 && rm /tmp/ts3.tar.bz2 \
 && rm -rf doc tsdns redist CHANGELOG \
      libts3db_mariadb.so libts3db_postgresql.so \
      ts3server_startscript.sh ts3server_minimal_runscript.sh

FROM debian:bookworm-slim@${DEBIAN_DIGEST}

RUN apt-get update \
 && apt-get install -y --no-install-recommends busybox-static ca-certificates libstdc++6 \
 && rm -rf /var/lib/apt/lists/* \
 && groupadd --gid 1000 ts3 \
 && useradd --uid 1000 --gid ts3 --home-dir /var/ts3server --shell /usr/sbin/nologin --no-create-home ts3 \
 && mkdir -p /var/ts3server /www \
 && chown ts3:ts3 /var/ts3server

COPY --from=fetch /opt/ts3server /opt/ts3server
RUN chown -R root:root /opt/ts3server \
 && chmod -R go-w /opt/ts3server
COPY web /www
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod 755 /usr/local/bin/docker-entrypoint.sh

ENV LANG=C.UTF-8 \
    TS3SERVER_LICENSE=accept \
    TS3_HOST="" \
    TS3_PORT=9987 \
    TS3_FILE_PORT=30033 \
    TS3_NAME="Teamspeak Server" \
    TS3_NOTICE="五湖四海，开一局！"

WORKDIR /var/ts3server

EXPOSE 9987/udp 30033/tcp 10011/tcp 10022/tcp 8080/tcp

HEALTHCHECK --interval=30s --timeout=10s --start-period=40s --retries=3 \
  CMD /bin/busybox nc -w 2 127.0.0.1 "${TS3_FILE_PORT:-30033}" < /dev/null && /bin/busybox wget -q --spider http://127.0.0.1:8080/healthz || exit 1

ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
