# geo-k8s

**A cloud-native geospatial platform on Kubernetes:** climate rasters in, map tiles out.

[![ci](https://github.com/YOUR_GITHUB_USER/geo-k8s/actions/workflows/ci.yaml/badge.svg)](https://github.com/YOUR_GITHUB_USER/geo-k8s/actions/workflows/ci.yaml)

geo-k8s runs a small but realistic geospatial stack on Kubernetes. A batch pipeline pulls
[WorldClim](https://www.worldclim.org/) bioclimatic layers, converts them to
Cloud-Optimized GeoTIFFs with GDAL, and serves them as dynamic web-map tiles through
[TiTiler](https://developmentseed.org/titiler/). The project is built in phases. Each phase adds
one layer of production Kubernetes practice. The end goal is a crop climate-suitability
mapping platform.

```mermaid
flowchart LR
  subgraph kind cluster
    direction LR
    J[Job: ingest-worldclim<br/>GDAL → COG] -->|writes| V[(PVC: raster-data)]
    V -->|reads, read-only| T1[TiTiler pod]
    V -->|reads, read-only| T2[TiTiler pod]
    S[Service: titiler] --> T1 & T2
    I[Traefik Ingress] --> S
  end
  W[(WorldClim zip<br/>HTTP range reads)] -.->|/vsizip//vsicurl/| J
  U[Browser / curl<br/>localhost:8080] --> I
```

## Quickstart (macOS, Apple Silicon or Intel)

```bash
brew install kind kubectl helm k9s     # plus a Docker runtime: OrbStack, Colima or Docker Desktop
git clone https://github.com/YOUR_GITHUB_USER/geo-k8s && cd geo-k8s
make up        # cluster → ingress → image → deploy → wait   (~5 min the first time)
make test      # end-to-end smoke test through the ingress
```

Then open the map of annual mean temperature (BIO1):

http://titiler.localtest.me:8080/cog/WebMercatorQuad/map.html?url=/data/worldclim/bio1.tif&rescale=-30,30&colormap_name=rdylbu_r

`make help` lists every target. `make down` deletes everything.

> Give your Docker runtime at least 4 CPUs and 6–8 GB RAM.

## What this demonstrates

| Area | Phase 1 implementation |
|---|---|
| Workloads | `Deployment` (rolling updates, `maxUnavailable: 0`), `Job` (retries, deadline), init container gating startup on data |
| Networking | `Service` (ClusterIP), `Ingress` via Traefik, kind port mapping to localhost |
| Storage | `PersistentVolumeClaim` with `WaitForFirstConsumer` scheduling, read-only mounts |
| Config | `ConfigMap`s for env vars **and** a script mounted as a file (Kustomize generator) |
| Reliability | startup, readiness and liveness probes; `PodDisruptionBudget`; resource requests/limits |
| Security | `restricted` Pod Security Standard on the namespace; non-root, read-only root FS, all capabilities dropped, seccomp |
| Supply chain | Own multi-arch (amd64 + arm64) image with fully pinned dependencies |
| CI | kubeconform schema checks, hadolint, shellcheck, multi-arch build, **full e2e on a kind cluster in GitHub Actions** |

## Roadmap

- [x] **Phase 1: Foundations.** kind cluster, ingest Job, TiTiler, Ingress, CI with e2e
- [ ] **Phase 2: Data layer.** MinIO object storage, PostGIS + pgSTAC via the CloudNativePG operator, STAC API
- [ ] **Phase 3: Workflows.** Argo Workflows DAG: fan-out ingest, a climate-suitability model step
- [ ] **Phase 4: Packaging.** Own Helm chart with environment values; Gateway API instead of Ingress
- [ ] **Phase 5: Scale and observe.** HPA, k6 load test, Prometheus + Grafana dashboards
- [ ] **Phase 6: GitOps.** Argo CD app-of-apps; images pushed to GHCR
- [ ] **Phase 7: Cloud.** Terraform + EKS/GKE, same chart

## Repository layout

```
apps/titiler/        Dockerfile + pinned requirements for the tile server
cluster/             kind cluster config, Traefik Helm values
k8s/base/            Kubernetes manifests (Kustomize)
scripts/             smoke test
docs/adr/            architecture decision records (the "why")
docs/learning/       notes and hands-on exercises per phase
.github/workflows/   CI
```

## Design decisions

- [ADR-0001](docs/adr/0001-ingress-controller.md): Traefik, not ingress-nginx (retired March 2026)
- [ADR-0002](docs/adr/0002-own-titiler-image.md): build our own multi-arch TiTiler image
- [ADR-0003](docs/adr/0003-phase1-storage.md): a PVC now, object storage in Phase 2

## Data

WorldClim v2.1 (Fick & Hijmans, 2017, *Int. J. Climatol.*), 10 arc-minute bioclimatic variables.
The ingest Job streams single bands out of the remote zip with GDAL range requests, so it never
downloads the whole archive.

## License

MIT
