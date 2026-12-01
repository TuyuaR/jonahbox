#!/bin/sh
set -eu

toml_str() {
    printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'
}

require() {
    eval "val=\${$1-}"
    if [ -z "$val" ]; then
        echo "Не задано $1. Укажите его в .env" >&2
        exit 1
    fi
}

bool() {
    case "$2" in
        true|false) ;;
        *)
            echo "$1 должно быть true или false" >&2
            exit 1
            ;;
    esac
}

one_of() {
    name=$1
    val=$2
    shift 2
    for ok in "$@"; do
        if [ "$val" = "$ok" ]; then
            return
        fi
    done
    echo "$name должно быть одним из: $*" >&2
    exit 1
}

port() {
    case "$2" in
        ''|*[!0-9]*)
            echo "$1 должно быть числом" >&2
            exit 1
            ;;
    esac
}

require ACCESSIBLE_HOST

: "${TUI:=false}"
: "${CACHE_MODE:=oneshot}"
: "${DOODLES_RENDER:=true}"
: "${TTS_PIPER_BIN:=piper-tts}"
: "${TTS_FFMPEG_BIN:=ffmpeg}"
: "${TTS_OP_MODE:=proxy}"
: "${ECAST_OP_MODE:=native}"
: "${ECAST_SERVER_URL:=https://ecast.jackboxgames.com}"
: "${BLOBCAST_OP_MODE:=native}"
: "${BLOBCAST_SERVER_URL:=https://blobcast.jackboxgames.com}"
: "${HTTP_PORT:=8080}"
: "${HTTPS_PORT:=4343}"
: "${BLOBCAST_PORT:=38203}"

bool TUI "$TUI"
bool DOODLES_RENDER "$DOODLES_RENDER"
one_of CACHE_MODE "$CACHE_MODE" online oneshot offline
one_of TTS_OP_MODE "$TTS_OP_MODE" native proxy
one_of ECAST_OP_MODE "$ECAST_OP_MODE" native proxy
one_of BLOBCAST_OP_MODE "$BLOBCAST_OP_MODE" native proxy
port HTTP_PORT "$HTTP_PORT"
port HTTPS_PORT "$HTTPS_PORT"
port BLOBCAST_PORT "$BLOBCAST_PORT"

cat > /app/config.toml << EOF
accessible_host = "$(toml_str "$ACCESSIBLE_HOST")"
tui = ${TUI}

[cache]
cache_path = "jb_cache"
cache_mode = "$(toml_str "$CACHE_MODE")"

[doodles]
render = ${DOODLES_RENDER}
path = "doodle_renders"

[tts]
piper_bin = "$(toml_str "$TTS_PIPER_BIN")"
ffmpeg_bin = "$(toml_str "$TTS_FFMPEG_BIN")"
voices_path = "voices"
tts_dir = "tts"
op_mode = "$(toml_str "$TTS_OP_MODE")"

[ecast]
op_mode = "$(toml_str "$ECAST_OP_MODE")"
server_url = "$(toml_str "$ECAST_SERVER_URL")"

[blobcast]
op_mode = "$(toml_str "$BLOBCAST_OP_MODE")"
server_url = "$(toml_str "$BLOBCAST_SERVER_URL")"

[tls]
cert = "certs/cert.pem"
key = "certs/key.pem"

[ports]
https = ${HTTPS_PORT}
blobcast = ${BLOBCAST_PORT}
http = ${HTTP_PORT}
EOF

exec jonahbox
