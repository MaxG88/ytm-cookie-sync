# Changelog

## 0.4.1 – prebuilt image
- GitHub Actions builds the image (amd64 + arm64) and publishes it to `ghcr.io/maxg88/ytm-cookie-sync`; `docker-compose.yml` pulls it (`pull_policy: always`) instead of building on the Docker host. Fixes Portainer deployments failing with `listing workers for Build: failed to list workers`.
- Removed `portainer-stack.yml`: `docker-compose.yml` now works for repository and web editor stacks alike.
- Removed `YTM_PANEL_URL`; put the panel link in your Home Assistant notification automation instead (example in the README).

## 0.4.0 – standalone Docker container
This fork no longer runs as a Home Assistant app; it is a plain Docker container (see README).
- Image based on `alpine:3.24`; `Dockerfile`, `docker-compose.yml`, `portainer-stack.yml` and `.env.example` at the repo root, app code in `app/`.
- Configuration through `YTM_*` environment variables (or `YTM_<NAME>_FILE` for Docker secrets), validated at startup: invalid values stop the container with a clear `Configuration error: …` message.
- Home Assistant is optional: `YTM_HA_URL` + `YTM_HA_TOKEN` publish `sensor.ytm_cookie_sync`.
- Removed built-in notifications (`notify_service`, persistent notification); notify with a Home Assistant automation on the sensor instead (example in the README).
- Web panel served directly on port 8099, restricted by `YTM_ALLOWED_NETWORKS` (addresses or CIDRs).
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
