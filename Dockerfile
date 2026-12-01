# syntax=docker/dockerfile:1

FROM rust:1-bookworm AS builder

RUN apt-get update \
    && apt-get install -y --no-install-recommends pkg-config libssl-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /src

COPY Cargo.toml Cargo.lock ./
RUN mkdir src \
    && printf 'fn main() {}\n' > src/main.rs \
    && cargo build --release --locked \
    && rm -rf src \
        target/release/jonahbox \
        target/release/deps/jonahbox-* \
        target/release/.fingerprint/jonahbox-*

COPY src ./src
# Copied sources keep their original mtimes, which are older than the
# dependency build. Cargo treats that as "unchanged" and would ship the stub.
RUN find src -type f -exec touch {} + \
    && cargo build --release --locked

FROM debian:bookworm-slim AS runtime

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        libssl3 \
        ffmpeg \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY --from=builder /src/target/release/jonahbox /usr/local/bin/jonahbox
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh

RUN mkdir -p /app/jb_cache /app/doodle_renders /app/tts /app/voices /app/certs

# Порты по умолчанию. Фактические значения задаёт .env.
EXPOSE 8080 4343 38203

VOLUME ["/app/jb_cache", "/app/doodle_renders", "/app/tts", "/app/voices"]

ENV RUST_LOG=info

ENTRYPOINT ["/bin/sh", "/usr/local/bin/docker-entrypoint.sh"]
