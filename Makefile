# geo-k8s: local geospatial platform on Kubernetes
# `make help` lists targets.

CLUSTER      ?= geo-k8s
NAMESPACE    ?= geo-k8s
IMG          ?= geo-k8s/titiler:dev
KIND_CONFIG  ?= cluster/kind.yaml
# Pin the chart for reproducible installs, e.g. TRAEFIK_CHART_VERSION=39.0.0
# (find versions with: helm search repo traefik/traefik --versions | head)
TRAEFIK_CHART_VERSION ?= 42.3.0
BASE_URL     ?= http://titiler.localtest.me:8080
COG          ?= s3://rasters/worldclim/bio1.tif

.DEFAULT_GOAL := help
.PHONY: help prereqs up cluster ingress image load secrets deploy wait status demo test \
        lint logs reingest freeze down

help: ## Show this help
	@awk 'BEGIN{FS=":.*##"} /^[a-zA-Z_-]+:.*##/ {printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

prereqs: ## Check required CLIs are installed
	@for b in docker kind kubectl helm; do \
	  command -v $$b >/dev/null || { echo "missing: $$b  (brew install $$b)"; exit 1; }; \
	done; docker info >/dev/null 2>&1 || { echo "Docker daemon not running (start OrbStack/Colima/Docker Desktop)"; exit 1; }
	@echo "prereqs ok"

up: prereqs cluster ingress image load deploy wait demo ## Create everything from scratch

cluster: ## Create the kind cluster (idempotent)
	@kind get clusters | grep -qx $(CLUSTER) || kind create cluster --name $(CLUSTER) --config $(KIND_CONFIG)
	@kubectl config use-context kind-$(CLUSTER) >/dev/null

ingress: ## Install Traefik ingress controller via Helm
	helm repo add traefik https://traefik.github.io/charts --force-update >/dev/null
	helm upgrade --install traefik traefik/traefik \
	  --namespace traefik --create-namespace \
	  -f cluster/traefik-values.yaml \
	  $(if $(TRAEFIK_CHART_VERSION),--version $(TRAEFIK_CHART_VERSION)) \
	  --wait --timeout 5m

image: ## Build the TiTiler image for your machine's architecture
	docker build -t $(IMG) apps/titiler

load: ## Copy the local image into the kind nodes (no registry needed)
	kind load docker-image $(IMG) --name $(CLUSTER)

secrets: ## Generate local S3 credentials (git-ignored; skipped if they exist)
	./scripts/gen-secrets.sh k8s/base/secrets

deploy: secrets ## Apply the manifests
	kubectl apply -k k8s/base

wait: ## Block until storage is up, ingest finishes and TiTiler is rolled out
	kubectl -n $(NAMESPACE) rollout status statefulset/seaweedfs --timeout=5m
	kubectl -n $(NAMESPACE) wait --for=condition=complete job/ingest-worldclim --timeout=15m
	kubectl -n $(NAMESPACE) rollout status deploy/titiler --timeout=5m

status: ## What's running?
	kubectl -n $(NAMESPACE) get all,pvc,ingress,configmap,secret -o wide

demo: ## Print URLs to try
	@echo ""
	@echo "  Health   $(BASE_URL)/healthz"
	@echo "  Info     $(BASE_URL)/cog/info?url=$(COG)"
	@echo "  Map      $(BASE_URL)/cog/WebMercatorQuad/map.html?url=$(COG)&rescale=-30,30&colormap_name=rdylbu_r"
	@echo "  Precip   $(BASE_URL)/cog/WebMercatorQuad/map.html?url=s3://rasters/worldclim/bio12.tif&rescale=0,3000&colormap_name=ylgnbu"
	@echo "  API docs $(BASE_URL)/api.html"
	@echo ""

test: ## Smoke-test the running stack through the ingress
	BASE_URL=$(BASE_URL) ./scripts/smoke-test.sh

lint: secrets ## Validate manifests against the Kubernetes schemas
	kubectl kustomize k8s/base | docker run --rm -i ghcr.io/yannh/kubeconform:latest-alpine \
	  -strict -summary -kubernetes-version 1.34.0 -

logs: ## Tail logs of the ingest Job (all stages) and TiTiler
	-kubectl -n $(NAMESPACE) logs job/ingest-worldclim --all-containers --prefix --tail=50
	kubectl -n $(NAMESPACE) logs deploy/titiler --all-containers --tail=50 -f

reingest: ## Re-run the ingest Job (Jobs are immutable, so delete + recreate)
	kubectl -n $(NAMESPACE) delete job ingest-worldclim --ignore-not-found
	kubectl apply -k k8s/base
	kubectl -n $(NAMESPACE) wait --for=condition=complete job/ingest-worldclim --timeout=15m

freeze: ## Regenerate pinned TiTiler requirements (needs python3.13)
	python3 -m venv /tmp/titiler-venv && /tmp/titiler-venv/bin/pip install -q "titiler.application==2.4.0" "uvicorn[standard]"
	@{ echo "# Pinned runtime deps for the TiTiler image. Regenerate with: make freeze"; \
	   /tmp/titiler-venv/bin/pip freeze | grep -viE '^(pip|setuptools|wheel)=='; } > apps/titiler/requirements.txt

down: ## Delete the cluster
	kind delete cluster --name $(CLUSTER)
