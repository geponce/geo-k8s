# ADR-0001: Use Traefik as the ingress controller

**Status:** accepted (Phase 1). Revisit in Phase 4.

## Context

Most kind tutorials install **ingress-nginx**. Kubernetes SIG Network and the Security
Response Committee retired ingress-nginx in March 2026. It gets no further releases,
bug fixes or security patches. New projects should use Gateway API or another
maintained ingress controller.

## Decision

Install **Traefik** with its official Helm chart and expose it as a NodePort (30080).
kind maps that port to `localhost:8080`. Workloads use the standard `Ingress` API
(`ingressClassName: traefik`).

## Consequences

- Manifests stay portable: they use `networking.k8s.io/v1` Ingress with no
  controller-specific annotations.
- Traefik also implements **Gateway API**. Phase 4 moves to `Gateway` + `HTTPRoute`
  without changing controllers.
- Using port 8080 instead of 80 means no privileged ports and no conflicts with
  anything else on the laptop.
