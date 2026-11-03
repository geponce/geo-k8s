# ADR-0003: Phase 1 storage is a ReadWriteOnce PVC

**Status:** superseded by [ADR-0004](0004-object-storage.md) (Phase 2a).

## Context

The ingest Job writes COGs and TiTiler reads them. The simplest shared storage on kind
is the default `standard` StorageClass (local-path-provisioner), which only supports
`ReadWriteOnce`.

## Decision

Use one `ReadWriteOnce` PVC. The StorageClass uses `WaitForFirstConsumer`, so the volume
is created on the node where the first pod (the Job) is scheduled. The scheduler then
places every later pod that mounts it on that same node.

## Consequences

- Works with zero extra components, and it's a good way to see how volume topology
  drives scheduling.
- All TiTiler replicas are pinned to one node. That is not real high availability.
- **Phase 2** moves rasters to S3-compatible object storage (MinIO). TiTiler reads COGs
  over HTTP range requests, which is how this runs in the cloud. After that the tile
  servers are truly stateless and can scale across nodes.
