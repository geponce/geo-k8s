# ADR-0002: Build our own multi-arch TiTiler image

**Status:** accepted

## Context

- Developers run this on Apple Silicon (arm64). CI runs on amd64.
- The upstream TiTiler docs run the image with `--platform=linux/amd64`. An arm64 kind
  node cannot run an amd64-only image.
- While setting this up, an *unpinned* install of `titiler.application==2.0.1` crashed at
  startup because a newer FastAPI had changed an internal API. Pinning only the top-level
  package is not enough.

## Decision

- `apps/titiler/Dockerfile` installs TiTiler from PyPI on `python:3.13-slim`.
- `requirements.txt` pins **every** transitive dependency (`make freeze` regenerates it).
  All pinned packages ship `manylinux` aarch64 and x86_64 wheels, and the rasterio wheels
  bundle GDAL, so the image needs no compiler and no system GDAL.
- Runs as UID 10001 and works with a read-only root filesystem.
- CI builds `linux/amd64` and `linux/arm64` with Buildx on every push.

## Consequences

- We own updates. Dependabot or Renovate (a future improvement) should bump the pins.
- `make image` builds natively on the developer's machine, and `kind load` copies it
  into the nodes. No registry is needed locally.
