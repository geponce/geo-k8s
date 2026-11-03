# geo-k8s

**A cloud-native geospatial platform on Kubernetes:** climate rasters in, map tiles out.

[![ci](https://github.com/geponce/geo-k8s/actions/workflows/ci.yaml/badge.svg)](https://github.com/geponce/geo-k8s/actions/workflows/ci.yaml)

geo-k8s runs a small but realistic geospatial stack on Kubernetes. A batch pipeline pulls
[WorldClim](https://www.worldclim.org/) bioclimatic layers, converts them to
Cloud-Optimized GeoTIFFs with GDAL, stores them in S3-compatible object storage
([SeaweedFS](https://github.com/seaweedfs/seaweedfs)), and serves them as dynamic web-map
tiles through [TiTiler](https://developmentseed.org/titiler/). The project is built in phases. Each phase adds
one layer of production Kubernetes practice. The end goal is a crop climate-suitability
mapping platform.

```mermaid
flowchart LR
  U[Browser / curl<br/>localhost:8080] --> I
  W[(WorldClim zip)] -.->|HTTP range reads| C
  subgraph K["kind cluster (1 control-plane + 2 workers)"]
    I[Traefik Ingress] --> SV[Service: titiler]
    SV --> T1[TiTiler pod<br/>worker 1]
    SV --> T2[TiTiler pod<br/>worker 2]
    subgraph J["Job: ingest-worldclim (init-container stages)"]
      B[1. bucket-init<br/>admin key] --> C[2. cog<br/>GDAL → COG] --> P[3. upload<br/>ingest key]
    end
    P -->|S3 PUT| S[(SeaweedFS<br/>StatefulSet + PVC)]
    T1 -.->|S3 range GET<br/>read-only key| S
    T2 -.->|S3 range GET<br/>read-only key| S
  end
```

## Quickstart (macOS, Apple Silicon or Intel)

```bash
brew install kind kubectl helm k9s     # plus a Docker runtime: OrbStack, Colima or Docker Desktop
git clone https://github.com/geponce/geo-k8s && cd geo-k8s
make up        # cluster → ingress → image → deploy → wait   (~5 min the first time)
make test      # end-to-end smoke test through the ingress
```

Then open the map of annual mean temperature (BIO1):

http://titiler.localtest.me:8080/cog/WebMercatorQuad/map.html?url=s3://rasters/worldclim/bio1.tif&rescale=-30,30&colormap_name=rdylbu_r

`make help` lists every target. `make down` deletes everything.

> Give your Docker runtime at least 4 CPUs and 6–8 GB RAM.

## What this demonstrates

| Area | Implementation |
|---|---|
| Workloads | `Deployment` (rolling updates, `maxUnavailable: 0`), `StatefulSet` (stable identity + per-replica PVC), `Job` with a 3-stage init-container pipeline |
| Scheduling | `topologySpreadConstraints` across workers (`nodeTaintsPolicy: Honor`, per-revision balancing) |
| Networking | ClusterIP and **headless** Services, `Ingress` via Traefik, kind port mapping to localhost |
| Storage | S3-compatible object storage (SeaweedFS) on `volumeClaimTemplates`; COGs read with HTTP range requests |
| Config & secrets | `ConfigMap`s for env vars and mounted scripts; `Secret`s generated locally by Kustomize, **never committed**; least-privilege S3 identities (admin / ingest / read-only tiler) |
| Reliability | startup, readiness and liveness probes; `PodDisruptionBudget`; resource requests/limits |
| Security | `restricted` Pod Security Standard on the namespace; non-root, read-only root FS, all capabilities dropped, seccomp |
| Supply chain | Own multi-arch (amd64 + arm64) image with fully pinned dependencies |
| CI | kubeconform schema checks, hadolint, shellcheck, multi-arch build, **full e2e on a kind cluster in GitHub Actions** |

## Roadmap

- [x] **Phase 1: Foundations.** kind cluster, ingest Job, TiTiler, Ingress, CI with e2e
- [x] **Phase 2a: Object storage.** SeaweedFS (S3), stateless TiTiler spread across nodes, generated Secrets
- [ ] **Phase 2b: Catalog.** PostGIS + pgSTAC via the CloudNativePG operator, STAC API
- [ ] **Phase 3: Workflows.** Argo Workflows DAG: fan-out ingest, a climate-suitability model step
- [ ] **Phase 4: Packaging.** Own Helm chart with environment values; Gateway API instead of Ingress
- [ ] **Phase 5: Scale and observe.** HPA, k6 load test, Prometheus + Grafana dashboards
- [ ] **Phase 6: GitOps.** Argo CD app-of-apps; images pushed to GHCR
- [ ] **Phase 7: Cloud.** Terraform + EKS/GKE, same chart

## Repository layout

```
apps/titiler/        Dockerfile + pinned requirements for the tile server
cluster/             kind cluster config (3 nodes), Traefik Helm values
k8s/base/            Kubernetes manifests (Kustomize)
scripts/             smoke test, local secret generation
docs/adr/            architecture decision records (the "why")
docs/learning/       notes and hands-on exercises per phase
.github/workflows/   CI
```

## Design decisions

- [ADR-0001](docs/adr/0001-ingress-controller.md): Traefik, not ingress-nginx (retired March 2026)
- [ADR-0002](docs/adr/0002-own-titiler-image.md): build our own multi-arch TiTiler image
- [ADR-0003](docs/adr/0003-phase1-storage.md): Phase 1 PVC storage (superseded)
- [ADR-0004](docs/adr/0004-object-storage.md): SeaweedFS for object storage (MinIO community edition archived in 2026)

## Data

WorldClim v2.1 (Fick & Hijmans, 2017, *Int. J. Climatol.*), 10 arc-minute bioclimatic variables.
The ingest Job streams single bands out of the remote zip with GDAL range requests, so it never
downloads the whole archive. COGs are stored at `s3://rasters/worldclim/bioN.tif`.

## License

MIT
