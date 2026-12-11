#!/bin/sh
# Prepare data directories and permissions, then start the service.
set -e
DATA="${YTM_DATA_DIR:-/data}"
mkdir -p "$DATA/chromium"
chown -R chrome:chrome "$DATA/chromium"
chmod 700 "$DATA/chromium"
# $DATA traversable only (711) so the browser user "chrome" reaches its profile;
# all other files stay root-only (600).
chmod 711 "$DATA"
if [ -f "$DATA/state.json" ]; then chown root:root "$DATA/state.json"; chmod 600 "$DATA/state.json"; fi
if ! su-exec chrome sh -c "touch '$DATA/chromium/.write_test' && rm '$DATA/chromium/.write_test'"; then
  echo "ERROR: browser profile $DATA/chromium is not writable for user chrome" >&2
fi
cp /app/index.html /usr/share/novnc/index.html
exec python3 -u /app/ytm_sync.py
