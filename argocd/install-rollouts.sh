#!/usr/bin/env bash
# install-rollouts.sh — Installe Argo Rollouts dans le cluster (une seule fois)
# Usage: bash argocd/install-rollouts.sh

set -euo pipefail

echo "=== Installation Argo Rollouts ==="
kubectl create namespace argo-rollouts 2>/dev/null || echo "Namespace argo-rollouts déjà existant"
kubectl apply -n argo-rollouts \
  -f https://github.com/argoproj/argo-rollouts/releases/latest/download/install.yaml

echo ""
echo "=== Attente que le controller soit prêt ==="
kubectl wait --for=condition=available --timeout=120s \
  deployment/argo-rollouts -n argo-rollouts

echo ""
echo "=== Installation du plugin kubectl ==="
# macOS
if [[ "$(uname)" == "Darwin" ]]; then
  curl -LO "https://github.com/argoproj/argo-rollouts/releases/latest/download/kubectl-argo-rollouts-darwin-arm64"
  chmod +x kubectl-argo-rollouts-darwin-arm64
  sudo mv kubectl-argo-rollouts-darwin-arm64 /usr/local/bin/kubectl-argo-rollouts
else
  curl -LO "https://github.com/argoproj/argo-rollouts/releases/latest/download/kubectl-argo-rollouts-linux-amd64"
  chmod +x kubectl-argo-rollouts-linux-amd64
  sudo mv kubectl-argo-rollouts-linux-amd64 /usr/local/bin/kubectl-argo-rollouts
fi

echo ""
echo "✓ Argo Rollouts installé"
echo "  kubectl argo rollouts version"
