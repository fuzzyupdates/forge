# images/camoucat-harness/Dockerfile
FROM python:3.13-slim

LABEL org.opencontainers.image.source="https://github.com/fuzzyupdates/forge"
LABEL org.opencontainers.image.description="Camoucat browser with the FastAPI harness"
LABEL org.opencontainers.image.licenses="MIT"

# platformdirs resolves browser and GeoIP caches below this path, outside the
# runtime tmpfs mounted on /home/harness. fpgen lives in site-packages.
ENV XDG_CACHE_HOME=/opt/camoucat \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

COPY requirements.txt /tmp/requirements.txt

# Playwright supplies Firefox's runtime libraries; fonts affect rendering too.
# hadolint ignore=DL3008
RUN pip install --no-cache-dir -r /tmp/requirements.txt \
    && export DEBIAN_FRONTEND=noninteractive \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        fonts-freefont-ttf \
        fonts-liberation \
        fonts-noto-color-emoji \
        xvfb \
    && playwright install-deps firefox \
    && rm -rf /var/lib/apt/lists/* \
    && rm -f /tmp/requirements.txt

RUN groupadd --gid 1000 harness \
    && useradd --uid 1000 --gid 1000 --create-home harness \
    && mkdir -p /opt/camoucat /home/harness/.camoucat \
    && chown harness:harness /home/harness/.camoucat

# Bake the paired browser, GeoIP database, pinned fpgen model and per-OS
# fontconfig files into the image so read-only rootfs launches need no writes
# under XDG_CACHE_HOME.
RUN python -m camoucat fetch \
    && python -c "from camoucore.camoucat.utils import get_env_vars; [get_env_vars({}, o) for o in ('lin', 'mac', 'win')]" \
    && chown -R harness:harness /opt/camoucat

WORKDIR /srv/harness
COPY harness-src/services/camoucat-harness/ /srv/harness/

EXPOSE 11236
USER 1000:1000

# Keep this module path byte-matched to hermes-tooling@camoucat-harness.
CMD ["python", "-m", "uvicorn", "harness.main:app", "--host", "0.0.0.0", "--port", "11236"]
