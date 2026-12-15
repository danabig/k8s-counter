#!/usr/bin/env bash
# Create the local cluster, build the image, load it, and deploy.
# Needs: docker, kind, kubectl (brew install kind kubectl).
set -euo pipefail
cd "$(dirname "$0")/.."

if ! kind get clusters | grep -qx counter; then
  echo "==> Creating kind cluster (1 control plane + 2 workers)"
  kind create cluster --config kind/cluster.yaml
fi

echo "==> Installing metrics-server (needed by the autoscaler)"
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
# kind's kubelets use self-signed certificates; tell metrics-server to accept them.
kubectl -n kube-system patch deployment metrics-server --type=json \
  -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]' 2>/dev/null || true

echo "==> Building the image"
docker build -t counter:local --build-arg APP_VERSION="$(git rev-parse --short HEAD 2>/dev/null || echo local)" .

echo "==> Loading the image into the kind nodes (no registry needed)"
kind load docker-image counter:local --name counter

echo "==> Deploying the local overlay"
kubectl apply -k k8s/overlays/local
kubectl -n local rollout restart deployment/counter   # pick up a rebuilt image
kubectl -n local rollout status deployment/counter --timeout=180s

echo
kubectl -n local get pods -o wide
echo
echo "Open http://localhost:8080"
