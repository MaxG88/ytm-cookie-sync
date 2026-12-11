# YTM Cookie Sync – standalone Docker image (no Home Assistant Supervisor needed). amd64 and arm64.
ARG ALPINE_VERSION=3.24
FROM alpine:${ALPINE_VERSION}

# Chromium for the interactive sign-in, Xvfb + x11vnc + noVNC to show it in the web panel
RUN apk add --no-cache \
        python3 \
        py3-cryptography \
        tzdata \
        chromium \
        font-dejavu \
        font-noto \
        xvfb \
        x11vnc \
        novnc \
        su-exec \
    && adduser -D -h /home/chrome -s /sbin/nologin chrome

COPY app/ /app/
# strip Windows line endings in case the build context comes from a Windows checkout
RUN sed -i 's/\r$//' /app/run.sh && chmod 755 /app/run.sh

ENV YTM_DATA_DIR=/data \
    YTM_HTTP_PORT=8099 \
    TZ=UTC
VOLUME /data
EXPOSE 8099

HEALTHCHECK --interval=60s --timeout=10s --start-period=60s --retries=3 \
    CMD python3 -c "import urllib.request,os; urllib.request.urlopen('http://127.0.0.1:%s/api/status' % os.environ.get('YTM_HTTP_PORT','8099'), timeout=5)" || exit 1

STOPSIGNAL SIGTERM
CMD ["/app/run.sh"]
