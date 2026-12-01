# Johnbox

A private server implementation in Rust for modern Jackbox Games services.

**This project is not related to or endorsed by Jackbox Games, Inc.**

This project extends on the work of [InvoxiPlayGames](https://github.com/InvoxiPlayGames) over on her repo, [johnbox](https://github.com/InvoxiPlayGames/johnbox)

## Supported Software

### Tested known working games:

* The Jackbox Party Pack 2
* The Jackbox Party Pack 3
* The Jackbox Party Pack 4
* The Jackbox Party Pack 5
    * Mad Verse City (Uses TTS setup)
* The Jackbox Party Pack 6
* The Jackbox Party Pack 7
* The Jackbox Party Pack 8
* The Jackbox Party Pack 9
* The Jackbox Party Pack 10
    * FixyText (Uses TTS setup)
* Drawful 2 International

### Tested known non-working games:

* The Jackbox Party Pack
    * Disregards the `jbg.config.jet` files, and just contacts Jackbox's servers anyway

## Unimplemented features

* Room passcodes
* Audiences (WIP)
    * ATM, audience seems to work for all games, though I haven't tested audience with *every* game yet.
    - [x] Party Pack 10
    - [ ] Party Pack 9
    - [ ] Party Pack 8
    - [ ] Party Pack 7
    - [ ] Party Pack 6
    - [ ] Party Pack 5
    - [x] Party Pack 4
    - [x] Party Pack 3
    - [x] Party Pack 2
* Moderation features

## Usage

### Configuration

The configuration file is located in `config.toml`, and an example configuration is already in that file. Make sure you edit this before you run the server.

You should also edit the `jbg.config.jet` file in each minigame folder. and set the `serverUrl` parameter to the accessible host you set in `config.toml` (set the `joinUrl` parameter to change the URL displayed by the game to something different)

### Running

Building and running is relatively simple. Just install Rust and run

```shell
cargo run --release
```

Or look in [releases](releases) for a binary.

### Docker

The container runs the release binary on Debian. `ffmpeg` is included. Piper is not: the default TTS mode is `proxy`, so the server starts without it. Compose does not allocate a TTY, so the TUI stays off even when `TUI=true`.

Docker settings live in `.env`. Copy `.env.example` to `.env` and edit that file only. On startup the container writes `/app/config.toml` from those variables. `config.toml` in the repository is still what `cargo run` reads. After changing `.env`, apply it with `docker compose up -d` (`docker compose restart` keeps the previous environment).

| `.env` | Container path | Purpose |
| --- | --- | --- |
| `TLS_CERT_FILE`, `TLS_KEY_FILE` | `/app/certs/cert.pem`, `/app/certs/key.pem` | TLS certificate and private key |
| `CACHE_DIR` | `/app/jb_cache` | Cached `jackbox.tv` assets |
| `DOODLES_DIR` | `/app/doodle_renders` | Rendered doodles |
| `TTS_DIR` | `/app/tts` | Generated TTS audio |
| `VOICES_DIR` | `/app/voices` | Piper voice models |

The certificate files named in `.env` must already exist. A missing file makes Compose create a directory at that path, and the container then exits with `TLS Config failed`.

GitHub Actions workflow `.github/workflows/docker-publish.yml` publishes a `linux/amd64` image to the repository owner's GitHub Container Registry: `ghcr.io/<owner>/jonahbox:latest` or `ghcr.io/<owner>/jonahbox:unstable`. Run it manually from the Actions tab. No extra registry secrets are required.

#### Deploy on another server

1. Install Docker Engine and the Compose plugin, then clone this repository on the server.

2. Copy `.env.example` to `.env`. Set `ACCESSIBLE_HOST` to a hostname that the games and phones can reach over HTTPS. A bare LAN address such as `192.168.1.10` works only for devices on that network. Leave `HTTP_PORT`, `HTTPS_PORT`, and `BLOBCAST_PORT` at the defaults. The game expects these ports.

3. Create a certificate for that exact hostname. Players get a TLS error, and the game will not connect, unless the certificate is trusted on each device. Point `TLS_CERT_FILE` and `TLS_KEY_FILE` in `.env` at the two files.

   On a public hostname, use a certificate from a public CA (for example Let's Encrypt):

   ```shell
   sudo certbot certonly --standalone -d jackbox.example.com
   ```

   ```dotenv
   TLS_CERT_FILE=/etc/letsencrypt/live/jackbox.example.com/fullchain.pem
   TLS_KEY_FILE=/etc/letsencrypt/live/jackbox.example.com/privkey.pem
   ```

   On a LAN, [mkcert](https://github.com/FiloSottile/mkcert) produces a certificate the server will load. Install the mkcert CA on every computer and phone that will join:

   ```shell
   mkdir -p certs
   mkcert -install
   mkcert -cert-file certs/server.pem -key-file certs/server-key.pem jackbox.example.com 192.168.1.10
   ```

   ```dotenv
   TLS_CERT_FILE=./certs/server.pem
   TLS_KEY_FILE=./certs/server-key.pem
   ```

4. Open `8080/tcp`, `4343/tcp`, and `38203/tcp` on the host firewall, and forward those ports if the server is behind a router. Create a DNS record so `ACCESSIBLE_HOST` resolves to this machine.

5. Build and start:

   ```shell
   docker compose up -d --build
   ```

   To run a published image instead of building on the server, set `JONAHBOX_IMAGE` in `.env` to `ghcr.io/<owner>/jonahbox:latest`, then:

   ```shell
   docker compose pull
   docker compose up -d
   ```

6. Confirm the process stayed up and answers on all three ports. `serverUrl` in the JSON must be the `ACCESSIBLE_HOST` you configured.

   ```shell
   docker compose ps
   docker compose logs --tail 20
   curl -fsS http://127.0.0.1:8080/api/v2/app-configs/quiplash3
   curl -fsS https://127.0.0.1:4343/api/v2/app-configs/quiplash3
   curl -fsS https://127.0.0.1:38203/room
   ```

   A healthy HTTPS response looks like `{"ok":true,"body":{"settings":{"serverUrl":"jackbox.example.com"}}}`. The blobcast port returns `{"create":true,"server":"jackbox.example.com"}`. From a phone, open `https://<accessible_host>:4343/api/v2/app-configs/quiplash3` and check that the browser shows no certificate warning.

7. In each minigame's `jbg.config.jet`, set `serverUrl` to the same `ACCESSIBLE_HOST`, then start a room and join it from a phone.

For native TTS, put Piper voice files in `VOICES_DIR` and mount the `piper` binary into the container. Set `TTS_PIPER_BIN` to that path, leave `TTS_FFMPEG_BIN=ffmpeg`, and set `TTS_OP_MODE=native`.

### TTS

Mad Verse City and FixyText require a tts endpoint in order to generate the audio for the raps/the text messages. In native mode, this can be done using the [piper](https://github.com/rhasspy/piper) project. First set that up, then go [here](https://github.com/rhasspy/piper/blob/master/VOICES.md) and download the voices and their associated config files to the `voices_path` (Note that the expected name for config files is {voice}.onnx.json, and that it's not named that already). Voices are chosen at random from the `voices_path`, but they will be consistent for each player. You will also need [ffmpeg](https://ffmpeg.org/) installed.

### Caching games

There are shell scripts in this project that serve to cache game assets in the server's cache that can't be retrieved in one playthrough.

You can run each script with your `steam/steamapps/common` directory, and the server's accessible host (HTTPS required) as arguments.

The server should be running when you run these scripts.

```shell
sh update_dodoremi.sh "$HOME/.steam/steam/steamapps/common" "192.168.1.10"
```

- `update_dodoremi.sh`
    - Dependencies:
        - find
        - jq
        - parallel
        - curl
    - Caches the sounds for every instrument that can be loaded in the game
- `update_junktopia.sh`
    - Dependencies:
        - find
        - parallel
        - curl
    - Caches every item that can be bought in the game
- `update_timejinx.sh`
    - Dependencies:
        - find
        - parallel
        - curl
    - Caches every impostor image in the game
