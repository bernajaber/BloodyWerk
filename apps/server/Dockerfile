# syntax=docker/dockerfile:1
# Build dist/server on Linux with the Blood toolchain before building this runtime.
FROM debian:bookworm-slim
ARG REVISION=unknown
LABEL org.opencontainers.image.title="Bloodywerk server" \
      org.opencontainers.image.revision="$REVISION"
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl git postgresql-client \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 10001 bloodywerk \
    && useradd --uid 10001 --gid 10001 --home-dir /var/lib/bloodywerk --no-create-home --shell /usr/sbin/nologin bloodywerk \
    && install -d -m 0700 -o 10001 -g 10001 /var/lib/bloodywerk
COPY --chmod=0555 dist/server /usr/local/bin/bloodywerk-server
ENV HOME=/var/lib/bloodywerk \
    BLOODYWERK_DATA_DIR=/var/lib/bloodywerk \
    BLOODYWERK_HOST=127.0.0.1 \
    BLOODYWERK_PORT=4317 \
    BLOODYWERK_TOKEN_FILE=/run/secrets/operator
WORKDIR /var/lib/bloodywerk
USER 10001:10001
STOPSIGNAL SIGTERM
HEALTHCHECK --interval=30s --timeout=4s --start-period=5s --retries=3 \
    CMD curl --disable --noproxy '*' --fail --silent --max-time 3 "http://127.0.0.1:${BLOODYWERK_PORT}/healthz" >/dev/null || exit 1
ENTRYPOINT ["/usr/local/bin/bloodywerk-server"]
