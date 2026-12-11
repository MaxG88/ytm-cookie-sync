# Changelog

## 0.4.0 – standalone Docker container
This fork no longer runs as a Home Assistant app; it is a plain Docker container (see README).
- Image based on `alpine:3.24`; `Dockerfile`, `docker-compose.yml`, `portainer-stack.yml` and `.env.example` at the repo root, app code in `app/`.
- Configuration through `YTM_*` environment variables (or `YTM_<NAME>_FILE` for Docker secrets), validated at startup: invalid values stop the container with a clear `Configuration error: …` message.
- Home Assistant is optional: `YTM_HA_URL` + `YTM_HA_TOKEN` publish `sensor.ytm_cookie_sync`.
- Removed built-in notifications (`notify_service`, persistent notification); notify with a Home Assistant automation on the sensor instead (example in the README).
- Web panel served directly on port 8099, restricted by `YTM_ALLOWED_NETWORKS` (addresses or CIDRs); `YTM_PANEL_URL` is shown in the `login_required` message.
- Commands via `POST /api/<command>` instead of `hassio.addon_stdin`.
- Docker `HEALTHCHECK` instead of the Supervisor watchdog.
- Removed the Home Assistant app files (`config.yaml`, `build.yaml`, `repository.yaml`, translations, `DOCS.md`).

## 0.3.1
- Re-publish `sensor.ytm_cookie_sync` within a minute after a Home Assistant restart (previously it was missing until the next check).

## 0.3.0
- First public version.
- Cookies are read directly from the Chromium profile database (no remote-controlled browser).
- Hand-over to Music Assistant through the official setup-flow API (MA validates premium itself and rolls back on failure).
- Music Assistant restart detection, deep check, limited retries with back-off.
- Sign-in panel (noVNC through ingress) starts automatically when a new sign-in is required; sign-in is finished automatically once new cookies are detected.
- English and German texts; amd64 and aarch64.
