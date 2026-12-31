# syntax=docker/dockerfile:1
# Build dist/server on Linux with the Blood toolchain before building this runtime.
FROM debian:bookworm-slim
ARG REVISION=unknown
LABEL org.opencontainers.image.title="Bloodywerk server" \
      org.opencontainers.image.revision="$REVISION"
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl git openssl postgresql-client \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 10001 bloodywerk \
    && useradd --uid 10001 --gid 10001 --home-dir /var/lib/bloodywerk --no-create-home --shell /usr/sbin/nologin bloodywerk \
    && install -d -m 0700 -o 10001 -g 10001 /var/lib/bloodywerk
COPY --chmod=0555 dist/server /usr/local/bin/bloodywerk-server
# Leave HOST and PORT to the native loopback defaults and platform overrides.
# Use the lowest-priority prefix so existing service variables still win.
ENV HOME=/var/lib/bloodywerk \
    ROKURA_DATA_DIR=/var/lib/bloodywerk \
    ROKURA_TOKEN_FILE=/run/secrets/operator
WORKDIR /var/lib/bloodywerk
USER 10001:10001
STOPSIGNAL SIGTERM
HEALTHCHECK --interval=30s --timeout=4s --start-period=5s --retries=3 \
    CMD port="${BLOODYWERK_PORT:-${N8N_WERK_PORT:-${N8N_LOOP_PORT:-${ROKURA_PORT:-${PORT:-4317}}}}}" && \
        bind="${BLOODYWERK_HOST:-${N8N_WERK_HOST:-${N8N_LOOP_HOST:-${ROKURA_HOST:-127.0.0.1}}}}" && \
        case "$bind" in ::1|'[::1]') probe='[::1]' ;; *) probe=127.0.0.1 ;; esac && \
        curl --disable --noproxy '*' --fail --silent --max-time 3 "http://$probe:$port/healthz" >/dev/null || exit 1
ENTRYPOINT ["/usr/local/bin/bloodywerk-server"]
