#!/bin/sh
# Mounted into the ingest Job from a ConfigMap (see kustomization.yaml).
# Streams individual GeoTIFFs out of the remote WorldClim zip with GDAL's
# /vsizip//vsicurl/ chain (HTTP range requests only, no full download),
# then writes Cloud-Optimized GeoTIFFs to the shared volume.
set -eu

mkdir -p "$OUTPUT_DIR"

for v in $BIO_VARIABLES; do
  src="/vsizip//vsicurl/${WORLDCLIM_ZIP_URL}/${WORLDCLIM_PREFIX}_${v}.tif"
  dst="${OUTPUT_DIR}/bio${v}.tif"

  # Idempotent: Jobs can be retried, so skip work that's already done.
  if [ -f "$dst" ]; then
    echo "[skip] $dst already exists"
    continue
  fi

  echo "[cog ] $src -> $dst"
  # Write to a temp file, then rename. A half-written file is never
  # visible to TiTiler.
  gdal_translate -q \
    -of COG \
    -co COMPRESS=DEFLATE \
    -co PREDICTOR=YES \
    -co OVERVIEWS=AUTO \
    -co BLOCKSIZE=512 \
    "$src" "${dst}.tmp"
  mv "${dst}.tmp" "$dst"
  gdalinfo "$dst" | sed -n '1,12p'
done

echo "[done] $(find "$OUTPUT_DIR" -name '*.tif' | wc -l) COG(s) in $OUTPUT_DIR"
