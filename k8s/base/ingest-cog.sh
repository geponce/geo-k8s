#!/bin/sh
# Stage 1 of the ingest Job (GDAL init container).
# Streams individual GeoTIFFs out of the remote WorldClim zip with GDAL's
# /vsizip//vsicurl/ chain (HTTP range requests: only the requested bands are
# transferred, never the whole archive), and writes Cloud-Optimized GeoTIFFs to
# a scratch volume shared with the upload stage.
set -eu

mkdir -p "$WORK_DIR"

for v in $BIO_VARIABLES; do
  src="/vsizip//vsicurl/${WORLDCLIM_ZIP_URL}/${WORLDCLIM_PREFIX}_${v}.tif"
  dst="${WORK_DIR}/bio${v}.tif"

  echo "[cog ] $src -> $dst"
  gdal_translate -q \
    -of COG \
    -co COMPRESS=DEFLATE \
    -co PREDICTOR=YES \
    -co OVERVIEWS=AUTO \
    -co BLOCKSIZE=512 \
    "$src" "$dst"
  gdalinfo "$dst" | sed -n '1,4p'
done

echo "[done] $(find "$WORK_DIR" -name '*.tif' | wc -l) COG(s) ready for upload"
