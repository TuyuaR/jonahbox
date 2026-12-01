# Развёртывание на Ubuntu

Инструкция для запуска контейнера Jonahbox на сервере Ubuntu. Общее описание проекта и список игр — в [README.md](README.md).

Конфиг Nginx менять не нужно. Игра и телефоны подключаются не к 80/443, а напрямую к портам из `.env`: **HTTP_PORT** (8080), **HTTPS_PORT** (4343) и **BLOBCAST_PORT** (38203). Сертификат читает сам процесс внутри контейнера, а не Nginx.

Существующий сайт на 80/443 можно оставить как есть. Не добавляйте для Jonahbox `proxy_pass` и не занимайте этими тремя портами другие программы. Если Nginx уже слушает **8080**, освободите порт или смените `HTTP_PORT` в `.env`. Порты **4343** и **38203** лучше не менять: на них рассчитывает игра.

## Что понадобится

- Ubuntu с доступом по SSH и правами `sudo`
- Домен, который указывает на этот сервер (`ACCESSIBLE_HOST` в `.env`)
- Открытые наружу порты **8080/tcp**, **4343/tcp**, **38203/tcp**
- Docker Engine и плагин Compose

В образе уже есть `ffmpeg`. Piper внутрь образа не входит. При `TTS_OP_MODE=proxy` он не нужен для старта.

Все настройки контейнера задаются в `.env`. `config.toml` в репозитории нужен только для запуска через `cargo run`. При старте контейнер собирает свой `/app/config.toml` из переменных. После правки `.env` применяйте её командой `docker compose up -d`: один `docker compose restart` оставляет старое окружение.

## 1. Установить Docker

```shell
sudo apt update
sudo apt install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo usermod -aG docker "$USER"
```

Выйдите из SSH и зайдите снова, чтобы группа `docker` применилась. Проверка: `docker compose version`.

## 2. Склонировать репозиторий

```shell
git clone <url-репозитория> jonahbox
cd jonahbox
```

## 3. Настроить `.env`

```shell
cp .env.example .env
```

- `ACCESSIBLE_HOST` — домен, по которому игра и телефоны открывают сервер по HTTPS. Пример: `jackbox.example.com`.
- `HTTP_PORT`, `HTTPS_PORT` и `BLOBCAST_PORT` оставьте `8080`, `4343` и `38203`.
- `TLS_CERT_FILE` и `TLS_KEY_FILE` — пути к файлам сертификата на этом сервере. Их выпускает следующий шаг.

`TUI` можно не трогать. В Compose нет TTY, поэтому интерфейс в терминале не запустится.

## 4. Получить сертификат

Нужен сертификат, которому доверяют игра и телефон. Имя в сертификате должно совпадать с `ACCESSIBLE_HOST`.

Nginx при этом занимает порт 80, поэтому режим Certbot `standalone` не используйте. Получите сертификат через уже работающий Nginx:

```shell
sudo apt install -y certbot python3-certbot-nginx
sudo certbot certonly --nginx -d jackbox.example.com
```

Certbot допишет в сайт Nginx только то, что нужно для выпуска сертификата. Отдельный `server` для портов Jonahbox не добавляйте.

В `.env` укажите выпущенные файлы:

```dotenv
TLS_CERT_FILE=/etc/letsencrypt/live/jackbox.example.com/fullchain.pem
TLS_KEY_FILE=/etc/letsencrypt/live/jackbox.example.com/privkey.pem
```

Ключ в `/etc/letsencrypt` читается от root. Контейнер тоже запускается от root, поэтому отдельный пользователь для ключа не нужен.

Сертификат загружается только при старте процесса. После `certbot renew` перезапустите контейнер:

```shell
docker compose restart
```

Удобно повесить это на renew-hook Certbot:

```shell
sudo mkdir -p /etc/letsencrypt/renewal-hooks/deploy
sudo tee /etc/letsencrypt/renewal-hooks/deploy/jonahbox.sh > /dev/null << 'EOF'
#!/bin/sh
cd /path/to/jonahbox && docker compose restart
EOF
sudo chmod +x /etc/letsencrypt/renewal-hooks/deploy/jonahbox.sh
```

Замените `/path/to/jonahbox` на каталог, куда склонирован репозиторий.

## 5. Открыть порты

Если включён `ufw`:

```shell
sudo ufw allow 8080/tcp
sudo ufw allow 4343/tcp
sudo ufw allow 38203/tcp
sudo ufw status
```

Правила Nginx для 80 и 443 не заменяют эти три порта. Если сервер за роутером, пробросьте **8080**, **4343** и **38203** на эту машину. DNS-запись `ACCESSIBLE_HOST` должна указывать на внешний адрес сервера.

## 6. Запустить контейнер

Сборка на самом сервере:

```shell
docker compose up -d --build
```

Либо уже опубликованный образ `linux/amd64`. В `.env` задайте `JONAHBOX_IMAGE=<пользователь Docker Hub>/jonahbox:latest`, затем:

```shell
docker compose pull
docker compose up -d
```

Неверный `TLS_CERT_FILE` или `TLS_KEY_FILE` приводит к перезапуску контейнера. В логе будет `TLS Config failed` и `No such file or directory`.

## 7. Проверить

```shell
docker compose ps
docker compose logs --tail 30
curl -fsS http://127.0.0.1:8080/api/v2/app-configs/quiplash3
curl -fsS https://127.0.0.1:4343/api/v2/app-configs/quiplash3
curl -fsS https://127.0.0.1:38203/room
```

В ответе HTTPS должно быть `"serverUrl":"jackbox.example.com"`. Порт blobcast отвечает `{"create":true,"server":"jackbox.example.com"}`.

С телефона откройте `https://jackbox.example.com:4343/api/v2/app-configs/quiplash3`. Браузер не должен предупреждать о сертификате. Затем в `jbg.config.jet` каждой игры пропишите тот же хост в `serverUrl`, запустите комнату и зайдите в неё с телефона.

## Каталоги данных

| Переменная в `.env` | В контейнере | Зачем |
| --- | --- | --- |
| собирается при старте | `/app/config.toml` | Конфигурация процесса |
| `TLS_CERT_FILE`, `TLS_KEY_FILE` | `/app/certs/cert.pem`, `/app/certs/key.pem` | TLS |
| `CACHE_DIR` | `/app/jb_cache` | Кэш `jackbox.tv` |
| `DOODLES_DIR` | `/app/doodle_renders` | Готовые рисунки |
| `TTS_DIR` | `/app/tts` | Аудио TTS |
| `VOICES_DIR` | `/app/voices` | Голоса Piper |

Для своего TTS положите модели в каталог `VOICES_DIR`, смонтируйте бинарник Piper в контейнер, укажите его путь в `TTS_PIPER_BIN`, оставьте `TTS_FFMPEG_BIN=ffmpeg` и поставьте `TTS_OP_MODE=native`.
