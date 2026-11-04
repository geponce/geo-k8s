# Phase 2a: Object storage. Learning notes and exercises

What changed since Phase 1:

```
Phase 1:  Job ──writes──► PVC (one node) ◄──reads── TiTiler ×2 (forced onto that node)
Phase 2a: Job ──S3 PUT──► SeaweedFS (StatefulSet + own PVC) ◄──S3 range GET── TiTiler ×2 (any node)
```

New concepts: **StatefulSet**, **headless Service**, **volumeClaimTemplates**,
**Secrets** (and generating them safely), **multi-stage init containers**,
**topologySpreadConstraints**, and the **Downward API**.

## 0. Recreate the cluster (3 nodes now)

The kind config changed, which you can't apply to a running cluster:

```bash
make down && make up
kubectl get nodes                                    # control-plane + 2 workers
```

## 1. StatefulSet vs Deployment

```bash
kubectl -n geo-k8s get statefulset,pods -l app.kubernetes.io/name=seaweedfs
kubectl -n geo-k8s get pvc                           # data-seaweedfs-0, created from the template
kubectl -n geo-k8s delete pod seaweedfs-0            # it comes back with the SAME name and SAME PVC
kubectl -n geo-k8s get pods -w
```

Compare with `kubectl -n geo-k8s delete pod -l app.kubernetes.io/name=titiler`: those come
back with **new random names**. Deployments are for interchangeable replicas.
StatefulSets are for replicas with an identity and their own data.

**Question for the notebook:** what happens to `data-seaweedfs-0` when you delete the
StatefulSet? (It stays. Kubernetes never deletes data for you. Try it, then reapply.)

## 2. Headless Service and stable DNS

```bash
kubectl -n geo-k8s get svc seaweedfs seaweedfs-headless
# ClusterIP: one virtual IP that load-balances. Headless (None): DNS returns pod IPs directly.
kubectl -n geo-k8s exec deploy/titiler -- python3 -c \
  "import socket; print(socket.gethostbyname('seaweedfs-0.seaweedfs-headless'))"
```

## 3. Secrets

```bash
cat k8s/base/secrets/s3-credentials.env              # local file, git-ignored
git check-ignore -v k8s/base/secrets/s3.json         # proof it's never committed
kubectl -n geo-k8s get secret s3-credentials -o yaml  # values are base64, NOT encrypted
kubectl -n geo-k8s get secret s3-credentials -o jsonpath='{.data.TILER_ACCESS_KEY}' | base64 -d; echo
```

Key lesson: a Kubernetes Secret is **base64-encoded, not encrypted**. Anyone who can
`get secret` in the namespace can read it. Real protection comes from RBAC, encryption at
rest, and external secret managers (Sealed Secrets, External Secrets Operator), which is
Phase 6 material.

**Exercise (least privilege):** prove TiTiler's key is read-only.
```bash
kubectl -n geo-k8s exec deploy/titiler -- python3 -c "
import rasterio, numpy as np
with rasterio.open('s3://rasters/hack.tif','w',driver='GTiff',width=1,height=1,count=1,dtype='uint8') as d:
    d.write(np.zeros((1,1,1),'uint8'))"
```
It should fail with an access-denied error. That's the `tiler` identity doing its job.

## 4. The three-stage ingest pod

```bash
kubectl -n geo-k8s logs job/ingest-worldclim -c bucket-init
kubectl -n geo-k8s logs job/ingest-worldclim -c cog
kubectl -n geo-k8s logs job/ingest-worldclim -c upload
make reingest                                         # bucket-init now says "exists"
```

In k9s, watch the pod's STATUS go `Init:0/2` → `Init:1/2` → `PodInitializing` →
`Running` → `Completed`.

**Lesson: Kubernetes has no `depends_on`.** `kubectl apply` creates everything at once,
so the ingest Job can start before SeaweedFS is ready. The first version of this project
failed twice on every fresh cluster (`Init:Error` ×2, then `Completed` on the Job's third
retry). The fix is the Kubernetes way: each component **waits for and retries** its
dependencies (`bucket-init` polls the S3 endpoint) instead of assuming a startup order.

## 5. Spreading across nodes

```bash
kubectl -n geo-k8s get pods -l app.kubernetes.io/name=titiler -o wide   # one per worker
kubectl -n geo-k8s scale deploy/titiler --replicas=4                    # 2 + 2
kubectl -n geo-k8s scale deploy/titiler --replicas=5                    # 3 + 2 (maxSkew: 1)
```

**Exercise (node failure):** simulate losing a worker.
```bash
docker stop geo-k8s-worker2           # "pull the plug" on a node
kubectl get nodes -w                  # NotReady after ~40 s
make test                             # still PASSes: the other replica serves
docker start geo-k8s-worker2
```

Then do the same with whichever worker runs `seaweedfs-0`. Tiles fail, because storage
is a single point of failure. Write down why (ADR-0004, Consequences).

## Interview checklist after Phase 2a

- [ ] Deployment vs StatefulSet; what volumeClaimTemplates give you
- [ ] ClusterIP vs headless Service
- [ ] Secrets are base64, not encryption; how to keep them out of git
- [ ] Init containers: ordering, shared volumes, per-stage credentials
- [ ] topologySpreadConstraints vs podAntiAffinity
- [ ] Why tile servers read COGs from object storage (stateless, range requests)
- [ ] Why MinIO is no longer the default choice
