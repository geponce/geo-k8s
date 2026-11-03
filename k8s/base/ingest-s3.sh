#!/bin/sh
# S3 steps of the ingest Job (AWS CLI container). Usage: ingest-s3.sh bucket|upload
#   bucket - create the bucket if it doesn't exist (runs with ADMIN credentials)
#   upload - copy the COGs from the scratch volume (runs with INGEST credentials)
# The endpoint comes from AWS_ENDPOINT_URL in the s3-config ConfigMap.
set -eu

case "${1:-}" in
  bucket)
    if aws s3api head-bucket --bucket "$S3_BUCKET" >/dev/null 2>&1; then
      echo "[ok  ] bucket s3://$S3_BUCKET exists"
    else
      aws s3api create-bucket --bucket "$S3_BUCKET" >/dev/null
      echo "[new ] created bucket s3://$S3_BUCKET"
    fi
    ;;
  upload)
    for f in "$WORK_DIR"/*.tif; do
      key="${S3_PREFIX}/$(basename "$f")"
      aws s3 cp "$f" "s3://${S3_BUCKET}/${key}" --only-show-errors
      echo "[put ] s3://${S3_BUCKET}/${key}"
    done
    echo "--- s3://${S3_BUCKET}/${S3_PREFIX}/"
    aws s3 ls "s3://${S3_BUCKET}/${S3_PREFIX}/" --human-readable
    ;;
  *)
    echo "usage: $0 bucket|upload" >&2
    exit 2
    ;;
esac
