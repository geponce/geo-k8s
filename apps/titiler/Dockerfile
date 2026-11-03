# TiTiler dynamic tile server, built for linux/amd64 AND linux/arm64.
#
# Why not use the upstream image? Upstream docs run it with
# --platform=linux/amd64, which doesn't work on an arm64 kind node
# (Apple Silicon). Building our own also lets us pin every dependency
# and run as a non-root user with a read-only root filesystem.
# See docs/adr/0002-own-titiler-image.md
FROM python:3.13-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /app

# rasterio's bundled GDAL links against libexpat, which python:*-slim doesn't ship.
# hadolint ignore=DL3008
RUN apt-get update \
 && apt-get install -y --no-install-recommends libexpat1 \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin titiler

# rasterio wheels bundle GDAL, so no system GDAL packages are needed.
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

USER 10001

EXPOSE 8000

# --proxy-headers: we sit behind Traefik, so honor X-Forwarded-* to build
# correct tile URLs in TileJSON responses.
CMD ["uvicorn", "titiler.application.main:app", \
     "--host", "0.0.0.0", "--port", "8000", \
     "--workers", "1", \
     "--proxy-headers", "--forwarded-allow-ips", "*"]
