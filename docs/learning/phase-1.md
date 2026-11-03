# Phase 1: Learning notes and exercises

Do these in order with `k9s` open in a second terminal pane (`k9s -n geo-k8s`).
Each exercise is something you'll get asked about in an interview.

## 0. Mental model

Kubernetes is a set of **control loops**. You `apply` desired state (YAML) to the API
server. Controllers keep comparing actual state to desired state and act to close the gap.
Almost everything below is a variation on that idea.

```
kubectl apply → API server (etcd) → controllers (Deployment, Job, …) → scheduler → kubelet → containers
```

## 1. Look around

```bash
kubectl get nodes -o wide                    # 2 nodes: control-plane + worker
kubectl get ns
make status
kubectl -n geo-k8s get pods --show-labels
kubectl -n geo-k8s get pods -o wide          # NODE column: everything landed on one node. Why? (ADR-0003)
kubectl get pv                               # the volume backing the PVC
kubectl get pv -o jsonpath='{.items[0].spec.nodeAffinity}' ; echo
```

## 2. The Job

```bash
kubectl -n geo-k8s describe job ingest-worldclim
kubectl -n geo-k8s logs job/ingest-worldclim
make reingest                                # watch it skip existing files (idempotency)
```

**Exercise:** add BIO5 (max temperature of the warmest month) to `BIO_VARIABLES` in
`k8s/base/ingest-config.yaml`, run `make reingest`, then view
`/data/worldclim/bio5.tif` in the map viewer.

**Exercise (break it on purpose):** set the Job's memory limit to `64Mi` and add a new
band (e.g. `"1 12 7"`) so there's real work to do. Run `make reingest` and look for
`OOMKilled` in `kubectl -n geo-k8s describe pod -l job-name=ingest-worldclim`.
Count the retries (`backoffLimit`). Restore the limit afterwards.

## 3. Self-healing and scaling

```bash
kubectl -n geo-k8s delete pod -l app.kubernetes.io/name=titiler --wait=false
kubectl -n geo-k8s get pods -w               # ReplicaSet recreates them
kubectl -n geo-k8s scale deploy/titiler --replicas=4
kubectl -n geo-k8s get endpointslices -l kubernetes.io/service-name=titiler -o wide
```

## 4. Probes

**Exercise:** change the readiness probe path to `/nope` and `kubectl apply -k k8s/base`.
- What does `rollout status` do? (The new pods never become Ready.)
- Does traffic stop? (No. `maxUnavailable: 0` keeps the old pods serving.)
- Roll back: `kubectl -n geo-k8s rollout undo deploy/titiler`, then fix the YAML.

Then change the **liveness** path instead and watch the RESTARTS counter climb.
That's the difference between readiness and liveness.

## 5. Networking

```bash
kubectl -n geo-k8s port-forward svc/titiler 9000:80      # bypass the ingress
curl localhost:9000/healthz
kubectl -n geo-k8s run tmp --rm -it --image=curlimages/curl --restart=Never -- \
  curl -s http://titiler.geo-k8s.svc.cluster.local/healthz # cluster DNS
```

Notice the `run tmp` pod gets **rejected** by Pod Security Admission: it doesn't set
`runAsNonRoot`, etc. Read the error. Run it in the `default` namespace instead.
That's the `restricted` policy doing its job.

## 6. Rollouts

```bash
# change GDAL_CACHEMAX in the titiler-config ConfigMap (k8s/base/titiler.yaml)
kubectl apply -k k8s/base
kubectl -n geo-k8s rollout status deploy/titiler
```

Did the pods restart? **No.** Changing a ConfigMap doesn't roll pods that read it through
`envFrom`. Fix it with `kubectl -n geo-k8s rollout restart deploy/titiler`. In Phase 4,
a Helm checksum annotation makes this automatic.

## Interview checklist after Phase 1

- [ ] Deployment vs ReplicaSet vs Pod
- [ ] Job vs CronJob vs Deployment: when to use each
- [ ] Startup vs readiness vs liveness probes
- [ ] requests vs limits; what OOMKilled and CPU throttling mean
- [ ] ClusterIP vs NodePort vs LoadBalancer vs Ingress (vs Gateway API)
- [ ] PV vs PVC vs StorageClass; RWO vs RWX; WaitForFirstConsumer
- [ ] Why the ingress-nginx retirement matters
- [ ] Pod Security Standards (privileged / baseline / restricted)
