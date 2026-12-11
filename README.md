# YTM Cookie Sync

**Keep the YouTube Music provider of [Music Assistant](https://music-assistant.io) signed in – without copying browser cookies by hand.**

A standalone **Docker container** for everyone who uses [Music Assistant](https://github.com/music-assistant/server) with [YouTube Music](https://music-assistant.io/music-providers/youtube-music/) and is tired of the message *"Your YouTube Music cookies have expired"*. It needs no Home Assistant; if you have one, it publishes a status sensor there.

This is a fork of [fastbag/ytm-cookie-sync](https://github.com/fastbag/ytm-cookie-sync) (a Home Assistant app), converted to run as a plain Docker container. See [Changes from upstream](#changes-from-upstream).

> ⚠️ **Unofficial project.** Not affiliated with Music Assistant, Nabu Casa, Google or YouTube. Beta – use at your own risk.

---

## Contents
- [The problem](#the-problem)
- [How it works](#how-it-works)
- [What it can and cannot do](#what-it-can-and-cannot-do)
- [Requirements](#requirements)
- [Deploy](#deploy)
- [First run](#first-run)
- [When Google ends the session (re-login)](#when-google-ends-the-session-re-login)
- [Configuration](#configuration)
- [Home Assistant: sensor, notifications, commands](#home-assistant-sensor-notifications-commands)
- [Security and privacy](#security-and-privacy)
- [Troubleshooting](#troubleshooting)
- [FAQ](#faq)
- [Technical background](#technical-background)
- [Changes from upstream](#changes-from-upstream)
- [Credits](#credits)

---

## The problem
Music Assistant's YouTube Music provider authenticates with the **cookies of a logged-in browser session** (see the [official Music Assistant documentation](https://music-assistant.io/music-providers/youtube-music/)). You copy the `Cookie` header from your browser into Music Assistant – and after some time playback stops with `401 Unauthorized` or *"cookies have expired"*, and you have to do it again.

Why this happens:
- **Google rotates account cookies** in open YouTube browser tabs as a security measure (documented by [Music Assistant](https://music-assistant.io/music-providers/youtube-music/) and [yt-dlp](https://github.com/yt-dlp/yt-dlp/wiki/Extractors)). If you copy cookies from your everyday browser and keep using YouTube there, the copy in Music Assistant becomes invalid.
- **Music Assistant stores the cookie string statically.** Rotated cookies returned by YouTube are not saved back, and there is no built-in automatic renewal (checked in the source code of Music Assistant 2.10).

## How it works
The container runs its **own Chromium browser** – a dedicated session that is used *only* for Music Assistant (the "private window" idea from the Music Assistant docs, automated):

```
 You (once)                     YTM Cookie Sync container                    Music Assistant
 ──────────                     ─────────────────────────                    ───────────────
 sign in via panel ──► Chromium profile (persistent, /data volume)
                              │
                              ▼ reads cookies directly from the
                                cookie database (no remote control)
                              │
                              ▼ official setup-flow API ──────────────────► premium check,
                                (config/providers/reconfigure …)            rollback on error
                              ▲
 check every 30 min,          │ provider healthy? cookies still signed in?
 after MA restarts, ──────────┘
 deep check every 12 h
```

1. **One-time sign-in** in the container's web panel (the browser is shown via noVNC).
2. The container **reads the cookies directly from the browser's cookie database**. The browser is never remote-controlled (see [technical background](#technical-background) for why).
3. The cookies are handed over through Music Assistant's **official setup-flow API**. Music Assistant validates them with its own premium check and restores the previous values if they do not work. The container never edits Music Assistant files or databases.
4. It **monitors** Music Assistant: every 30 minutes (local only), about 60 s after every Music Assistant restart, and every 12 hours with one page request to YouTube.
5. If the provider fails, it re-reads the cookies and sends them again – with limited retries, no loops.
6. If Google has ended the session, the status (web panel and Home Assistant sensor) changes to `login_required`. You open the panel, the browser starts by itself with your e-mail pre-filled, you sign in and confirm on your phone – the container does the rest.

## What it can and cannot do
| ✅ Can | ❌ Cannot |
|---|---|
| Hand valid cookies to Music Assistant automatically | Sign in to Google **without you** after Google ended the session |
| Detect failures and Music Assistant restarts | Bypass 2FA, CAPTCHA or Google security checks (and never will) |
| Show clearly when a new sign-in is needed | Predict how long Google keeps a session alive |
| Run unattended on any Docker host | Make YouTube Music work without a Premium subscription |

## Requirements
- A Docker host, **amd64** or **arm64** (Portainer works; see [Deploy](#deploy)).
- **Music Assistant** 2.10 or newer (with the setup-flow API), reachable from the container, plus the **YT Music PO Token Generator** that Music Assistant's YouTube Music provider uses.
- A Google account with **YouTube Premium / YouTube Music Premium**.
- About 600 MB of disk space (Chromium).
- Optional: **Home Assistant** for the status sensor and notifications.

## Deploy
The image is built by GitHub Actions on every change and published as **`ghcr.io/maxg88/ytm-cookie-sync`** (amd64 + arm64, public – no registry login needed). Tags: `latest` (main branch), `sha-<commit>`, and `1.2.3` / `1.2` for version tags. Nothing is built on your Docker host.

Configuration goes entirely through **environment variables** ([list](#configuration)). `YTM_MA_URL` and `YTM_MA_TOKEN` are required; the compose file refuses to deploy without them.

**Create a Music Assistant token first.** In Music Assistant (as an **admin** user): **Settings → Profile → Long-lived access tokens → Create token**, name it e.g. `ytm_cookie_sync`, copy it. *(The token used by the Home Assistant integration is not sufficient – it has no permission to configure providers.)*

### Option A: Portainer repository stack (recommended)
1. **Stacks → Add stack → Repository**: enter this repo's URL and set the compose path to `docker-compose.yml`.
2. Set the environment variables (type them in, or fill in a copy of [`.env.example`](.env.example) and use **Load variables from .env file**).
3. **Deploy the stack**.

### Option B: Portainer web editor stack
**Stacks → Add stack → Web editor**: paste [`docker-compose.yml`](docker-compose.yml), set the variables and deploy.

### Option C: Docker Compose
```sh
cp .env.example .env      # fill it in
docker compose up -d
docker compose logs -f
```

### Updating
A push to `main` that changes the app or the `Dockerfile` publishes a new `latest` image after a few minutes (see the repo's **Actions** tab). Then click **Pull and redeploy** / **Update the stack** in Portainer (or `docker compose up -d`); the compose file sets `pull_policy: always`, so every deploy fetches the newest image. The Google sign-in survives because it lives in the `ytm-data` volume.

Portainer's automatic GitOps updates only react to commits in the repo, and can redeploy *before* the new image is published, so redeploy by hand after the Actions run has finished. To stay on a fixed version, replace `latest` in the compose file with a `sha-…` or version tag.

### Building the image yourself
Only needed if you change the code and don't use GitHub Actions: `docker build -t ghcr.io/maxg88/ytm-cookie-sync:latest .` on the Docker host, and remove `pull_policy: always` from the compose file so the local image is used.

### Networking
Music Assistant normally runs with `network_mode: host`, so point `YTM_MA_URL` at the host's LAN IP (`http://192.168.1.10:8095`). If both containers share a user-defined network, the service name works too (`http://music-assistant:8095`).

## First run
1. Keep `YTM_DRY_RUN=true` and start the container.
2. Open `http://<docker-host>:8099` and press **Start sign-in**. Accept the YouTube consent page, click *Sign in*, sign in with your Premium account and confirm on your phone if asked. Wait until your avatar is shown at the top right.
3. Wait **one minute**, then press **Sign-in finished**. The container log should show
   `Cookie database: … complete=True, YouTube check signed_in=True`.
4. Set `YTM_DRY_RUN=false` and redeploy (Portainer: **Update the stack**).
5. **No YouTube Music provider yet?** Press **Renew now** once in the panel – the container creates it in Music Assistant (or set `YTM_AUTO_CREATE_PROVIDER=true`). If a provider exists, it is taken over.
6. Check in Music Assistant that YouTube Music works. Done.

> 💡 Do **not** browse YouTube in the panel's browser afterwards and do **not** sign out there – that would rotate or end the session Music Assistant uses.

Day to day there is nothing to do. The panel and `sensor.ytm_cookie_sync` show `ok`. Your phone, TV and other devices keep their own Google sessions and are not affected.

## When Google ends the session (re-login)
Sooner or later Google may end the session (password change, security review, inactivity, …). Then:
1. The status changes to `login_required` (panel and Home Assistant sensor – [notify yourself with an automation](#home-assistant-sensor-notifications-commands)).
2. Open the web panel. The browser starts automatically with the Google sign-in page; your e-mail is pre-filled.
3. Enter your password, confirm on your phone.
4. The container detects the **new** cookies, finishes the sign-in by itself after ~45 s and hands them to Music Assistant.

## Configuration
Every variable can also be given as `YTM_<NAME>_FILE=/path/to/file` (Docker secrets). Invalid values stop the container with a single line such as `Configuration error: YTM_DRY_RUN='maybe' is not valid: use true or false`. Empty number or true/false variables fall back to the default.

| Variable | Default | Meaning |
|---|---|---|
| `YTM_MA_URL` | – (required) | Music Assistant address as seen from the container, e.g. `http://192.168.1.10:8095` |
| `YTM_MA_TOKEN` | – (required) | Long-lived token of a Music Assistant **admin** user |
| `YTM_YT_USERNAME` | – | Google e-mail (pre-filled at sign-in, sent to MA as username) |
| `YTM_HA_URL` | – | Home Assistant address, e.g. `http://192.168.1.10:8123` (optional, for the sensor) |
| `YTM_HA_TOKEN` | – | Home Assistant long-lived access token (Profile → Security) |
| `YTM_ALLOWED_NETWORKS` | all private ranges | Clients allowed to use the web panel: comma-separated addresses or CIDRs, e.g. `192.168.1.17` or `192.168.1.0/24`. Loopback is always allowed |
| `YTM_DRY_RUN` | `true` | Check everything, but send nothing to Music Assistant |
| `YTM_AUTO_CREATE_PROVIDER` | `false` | Create the YouTube Music provider if missing |
| `YTM_CHECK_INTERVAL_MINUTES` | `30` | Provider status check, 10–1440 (local, no Google requests) |
| `YTM_DEEP_CHECK_HOURS` | `12` | One YouTube page request to verify the cookies, 0–168; `0` = off |
| `YTM_MAX_RETRIES` | `3` | Failed renewals (1–10) before a 6 h pause |
| `YTM_MA_INSTANCE_ID` | – | Only with several YouTube Music providers |
| `YTM_LANGUAGE` | `en` | `en` / `de` for status messages and the panel |
| `YTM_LOG_LEVEL` | `info` | `debug`, `info`, `warning`, `error`. Logs never contain cookie values or tokens |
| `TZ` | `UTC` | Time zone for logs and timestamps, e.g. `America/Toronto` |
| `YTM_PORT` | `8099` | Host port of the web panel (compose files only) |
| `YTM_HTTP_PORT` | `8099` | Port inside the container (rarely needed) |
| `YTM_DATA_DIR` | `/data` | Data directory inside the container (rarely needed) |

## Home Assistant: sensor, notifications, commands
With `YTM_HA_URL` and `YTM_HA_TOKEN` set, the container publishes `sensor.ytm_cookie_sync` (it re-publishes it within a minute after a Home Assistant restart). It is created through Home Assistant's REST API, so it has no unique ID and cannot be edited in the UI, but it works in automations and dashboards.

| State | Meaning |
|---|---|
| `ok` | YouTube Music works in Music Assistant |
| `refreshing` | Renewal in progress |
| `login_required` | Google ended the session – sign in again in the panel |
| `login_mode` | Sign-in browser is open |
| `error` | A renewal attempt failed (see `message`); retry scheduled, or a 6 h pause after the last retry |
| `ma_error` | Music Assistant unreachable or token rejected |
| `no_provider` / `provider_disabled` | No (enabled) YouTube Music provider in MA |
| `dry_run` | Test mode: valid cookies found, nothing sent |

Attributes: `message`, `last_check`, `last_ok`, `last_refresh`, `last_refresh_result`, `browser_session`, `provider_state`, `retries`, `pushed_fingerprint` (short hash, never the cookie) and more.

**Notifications** are up to you. This automation notifies when a sign-in is needed or when the last retry failed; tapping the notification in the Home Assistant companion app opens the web panel (replace the address with yours):
```yaml
automation:
  - alias: "YouTube Music cookie sync needs attention"
    triggers:
      - trigger: state
        entity_id: sensor.ytm_cookie_sync
        to: [login_required, error]
    conditions:
      - "{{ trigger.from_state is not none }}"   # skip the re-publish after an HA restart
      - "{{ trigger.to_state.state != 'error' or trigger.to_state.attributes.retries | int(0) >= 3 }}"  # = YTM_MAX_RETRIES
    actions:
      - action: notify.mobile_app_my_phone
        data:
          title: "YouTube Music"
          message: "{{ trigger.to_state.attributes.message }}"
          data:
            url: "http://192.168.1.10:8099"        # opened on tap (iOS)
            clickAction: "http://192.168.1.10:8099" # opened on tap (Android)
```

**Commands** (`login`, `login_done`, `check`, `refresh`) are the panel buttons, also available over HTTP from allowed clients:
```sh
curl -X POST http://<docker-host>:8099/api/refresh
curl http://<docker-host>:8099/api/status
```
From Home Assistant, use a `rest_command` (Home Assistant's address must be in `YTM_ALLOWED_NETWORKS`):
```yaml
rest_command:
  ytm_cookie_sync_refresh:
    url: http://192.168.1.10:8099/api/refresh
    method: post
```

## Security and privacy
- The web panel has **no login**: `YTM_ALLOWED_NETWORKS` is the only restriction. During sign-in it streams a browser holding your Google session. Keep the port off the internet and narrow the allowlist to a trusted LAN/VLAN or a single device.
- The allowlist sees the client address as the container sees it. With normal port publishing on a Linux Docker host that is the real client IP; behind a reverse proxy or on Docker Desktop it is the proxy's or the bridge gateway's address (`172.x.0.1`). A rejected request is logged with the address the container saw.
- The `/data` volume contains a **valid Google session** at all times – keep backups of it encrypted.
- **No Google password** is stored; there is no automated Google sign-in and no 2FA/CAPTCHA circumvention. If you let **Chromium's password manager** save your password in the panel's browser, it is stored only weakly encrypted in the `/data` volume (Chromium on Linux without a keyring). Your decision.
- **Logs** never contain cookie values, tokens or authorization headers (only cookie names and a short fingerprint); an additional redaction filter masks anything cookie-like.
- The browser runs as a dedicated non-root user with `--no-sandbox` (the container has no user namespaces). VNC (x11vnc) listens on localhost inside the container only, and only while sign-in mode is active.

## Troubleshooting
| Symptom | Cause / fix |
|---|---|
| Container stops with `Configuration error: …` | The message names the variable and the allowed values. Fix it and redeploy. |
| Panel returns `403` | Your device is not in `YTM_ALLOWED_NETWORKS`. The log line `Rejected web panel request from …` shows the address the container saw. |
| `ma_error: … token is invalid` | Wrong token, or a token of the HA integration. Create a token as MA **admin**. |
| `ma_error: … Home Assistant system user not allowed` | You used the HA integration token. Use your own MA token. |
| `ma_error: … unreachable` | Check `YTM_MA_URL` from the container's point of view (MA with `network_mode: host` → the host's LAN IP). |
| `no_provider` | No YouTube Music provider yet → press **Renew now** once, or `YTM_AUTO_CREATE_PROVIDER=true`. |
| `login_required` right after signing in | Wait a minute before pressing *Sign-in finished*; make sure the avatar was visible. Did you sign out in the panel's browser? |
| Log: `consent page … inconclusive` | Accept the YouTube consent page in the sign-in browser once. |
| Panel shows nothing during sign-in | Reload the panel; the browser view only appears while sign-in mode is active. |
| MA: `PO Token server not reachable` | Start the **YT Music PO Token Generator**; check its URL in the MA provider settings. |
| No sensor in Home Assistant | Set both `YTM_HA_URL` and `YTM_HA_TOKEN`; the log says `Home Assistant API: …` when it is enabled. |

## FAQ
**Does this affect YouTube on my phone/TV?** No. Every device has its own Google session; the container only manages its own.

**Is Google's session bound to the IP address?** There is no evidence for that, and it rarely matters here: the container and Music Assistant normally share your network and public IP.

**Why not store the password/2FA secret/passkey for a fully automatic login?** Storing all sign-in factors on the server effectively disables 2FA for your whole Google account (mail, photos, payments), automated logins trigger Google security checks and may lock the account, and passkeys from a phone need Bluetooth proximity to the server. The re-login takes about 30 seconds and is rarely needed.

**How often do I have to sign in again?** Depends on Google. Typically weeks to months – not predictable.

**Can I use a separate Google account?** Yes – e.g. a YouTube Premium Family member account. The Music Assistant docs recommend a dedicated account.

## Technical background
- **No remote control:** During development, loading music.youtube.com in a browser controlled via the Chrome DevTools Protocol caused YouTube to **delete** the session cookies (`SID`, `SAPISID`, `__Secure-1PSID`, `LOGIN_INFO`, …). The container therefore never automates the browser; it reads the Chromium cookie database (AES-128-CBC, `--password-store=basic`) directly.
- **Clean shutdown:** Chromium only flushes unsaved cookies on `SIGINT`, not on `SIGTERM` – the sign-in browser is stopped with `SIGINT`.
- **Official API only:** `config/providers/reconfigure` / `config/providers/setup` + `config/flows/submit` (Music Assistant 2.10). Music Assistant performs its premium check (yt-dlp, format 141) and restores the previous setup data on failure.
- **Deep check:** one `GET https://music.youtube.com/` with the cookies, evaluating `LOGGED_IN` in the page config; response cookies are discarded.
- **Restart detection:** `GET /info` on Music Assistant every 15 s (no authentication).
- **Health check:** Docker's `HEALTHCHECK` polls `/api/status` inside the container.

## Changes from upstream
Based on [fastbag/ytm-cookie-sync](https://github.com/fastbag/ytm-cookie-sync) 0.3.1. The cookie reading, sign-in flow, Music Assistant API calls, retry logic and log redaction are unchanged.

| Upstream (Home Assistant app) | This fork (standalone Docker) |
|---|---|
| HA base image with s6 `with-contenv` | `alpine:3.24`, plain `/bin/sh` |
| Options in the app's configuration tab | `YTM_*` environment variables, validated at startup |
| HA API through the Supervisor | `YTM_HA_URL` + `YTM_HA_TOKEN` (optional) |
| Panel only reachable through HA ingress (admins) | Web panel on port 8099, limited by `YTM_ALLOWED_NETWORKS` |
| Built-in notifications (`notify_service`) | Sensor only; notify with an HA automation |
| Commands via `hassio.addon_stdin` | `POST /api/<command>` (e.g. HA `rest_command`) |
| Supervisor watchdog | Docker `HEALTHCHECK` |

## Credits
- [fastbag/ytm-cookie-sync](https://github.com/fastbag/ytm-cookie-sync) – the original Home Assistant app this fork is based on
- [Music Assistant](https://music-assistant.io) – the music server this container supports ([server](https://github.com/music-assistant/server), [YouTube Music provider docs](https://music-assistant.io/music-providers/youtube-music/))
- [yt-dlp](https://github.com/yt-dlp/yt-dlp) and [ytmusicapi](https://github.com/sigma67/ytmusicapi) – used by Music Assistant
- [noVNC](https://github.com/novnc/noVNC), [x11vnc](https://github.com/LibVNC/x11vnc), [Chromium](https://www.chromium.org)

License: [MIT](LICENSE)
