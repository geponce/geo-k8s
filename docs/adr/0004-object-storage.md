# ADR-0004: SeaweedFS for S3-compatible object storage

**Status:** accepted (Phase 2a). Supersedes [ADR-0003](0003-phase1-storage.md).

## Context

Phase 1 stored COGs on a node-local `ReadWriteOnce` PVC, which pinned every TiTiler
replica to one node. Cloud geospatial stacks keep COGs in object storage (S3, GCS) and
let tile servers read them with HTTP range requests. We want the same pattern locally.

The usual tutorial choice, **MinIO**, is no longer viable as open source. Its maintainers
stopped publishing community Docker images and binaries in October 2025, declared
maintenance mode in December 2025, and archived the repository in 2026.

Options considered:

| | License | Notes |
|---|---|---|
| **SeaweedFS** | Apache 2.0 | Mature and actively released; official multi-arch image; Helm chart and operator; all-in-one mode for small clusters |
| Garage | AGPL v3 | Lightweight, built for geo-distribution, but needs a cluster-layout bootstrap step after install |
| RustFS | Apache 2.0 | Positions itself as a MinIO successor, but open-sourced only in 2025 and has a smaller ecosystem |
| Ceph RGW (Rook) | LGPL | Overkill for a laptop |

## Decision

Run **SeaweedFS** as a single-replica `StatefulSet` (`weed server -s3`) with its own PVC
from `volumeClaimTemplates`. Expose the S3 API inside the cluster at
`seaweedfs.geo-k8s.svc.cluster.local:8333`.

Credentials:
- Three S3 identities with least privilege: `admin` (create buckets), `ingest` (read/write
  `rasters`), and `tiler` (read-only `rasters`).
- They're generated locally by `scripts/gen-secrets.sh`, turned into Secrets by Kustomize's
  `secretGenerator`, and **never committed** (`k8s/base/secrets/` is git-ignored).

## Consequences

- TiTiler is stateless, so its replicas spread across worker nodes
  (`topologySpreadConstraints`).
- The same manifests point at AWS S3 by changing only the `s3-config` ConfigMap and the
  credentials. That's the path to Phase 7.
- SeaweedFS itself is still a single pod on one node. That's acceptable for a laptop;
  production would run several replicas or use a managed object store.
- The cluster grew to 3 nodes (1 control-plane, 2 workers) so that spreading is real.
