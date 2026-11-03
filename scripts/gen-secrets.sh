#!/usr/bin/env bash
# Generate local S3 credentials for the cluster. Never committed: the output
# directory is in .gitignore, and Kustomize's secretGenerator turns these files
# into Kubernetes Secrets at deploy time.
#
# Three identities, least privilege:
#   admin  - may create buckets (used only by the Job's bucket-init step)
#   ingest - read/write objects in the "rasters" bucket
#   tiler  - read-only on the "rasters" bucket (TiTiler)
set -euo pipefail

DIR="${1:-k8s/base/secrets}"
BUCKET="${BUCKET:-rasters}"
ENV_FILE="$DIR/s3-credentials.env"
S3_JSON="$DIR/s3.json"

if [[ -f "$ENV_FILE" && -f "$S3_JSON" ]]; then
  echo "secrets already exist in $DIR (delete them to regenerate)"
  exit 0
fi

mkdir -p "$DIR"
umask 077   # files readable only by you

rand() { openssl rand -hex "$1"; }
ADMIN_AK="admin$(rand 6)";  ADMIN_SK="$(rand 24)"
INGEST_AK="ingest$(rand 6)"; INGEST_SK="$(rand 24)"
TILER_AK="tiler$(rand 6)";  TILER_SK="$(rand 24)"

cat > "$ENV_FILE" <<EOF
ADMIN_ACCESS_KEY=$ADMIN_AK
ADMIN_SECRET_KEY=$ADMIN_SK
INGEST_ACCESS_KEY=$INGEST_AK
INGEST_SECRET_KEY=$INGEST_SK
TILER_ACCESS_KEY=$TILER_AK
TILER_SECRET_KEY=$TILER_SK
EOF

# SeaweedFS S3 identity config ("Action:bucket" scopes an action to one bucket)
cat > "$S3_JSON" <<EOF
{
  "identities": [
    {
      "name": "admin",
      "credentials": [{ "accessKey": "$ADMIN_AK", "secretKey": "$ADMIN_SK" }],
      "actions": ["Admin", "Read", "Write", "List", "Tagging"]
    },
    {
      "name": "ingest",
      "credentials": [{ "accessKey": "$INGEST_AK", "secretKey": "$INGEST_SK" }],
      "actions": ["Read:$BUCKET", "Write:$BUCKET", "List:$BUCKET", "Tagging:$BUCKET"]
    },
    {
      "name": "tiler",
      "credentials": [{ "accessKey": "$TILER_AK", "secretKey": "$TILER_SK" }],
      "actions": ["Read:$BUCKET", "List:$BUCKET"]
    }
  ]
}
EOF

echo "wrote $ENV_FILE and $S3_JSON"
