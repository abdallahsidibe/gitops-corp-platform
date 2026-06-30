#!/usr/bin/env bash
# install-sealed-secrets.sh — Installe Bitnami Sealed Secrets (une seule fois)
# Usage: bash argocd/install-sealed-secrets.sh

set -euo pipefail

echo "=== Installation Sealed Secrets Controller ==="
kubectl apply -f https://github.com/bitnami-labs/sealed-secrets/releases/latest/download/controller.yaml

echo ""
echo "=== Attente que le controller soit prêt ==="
kubectl wait --for=condition=available --timeout=120s \
  deployment/sealed-secrets-controller -n kube-system

echo ""
echo "=== Installation de kubeseal CLI ==="
if [[ "$(uname)" == "Darwin" ]]; then
  brew install kubeseal
else
  KUBESEAL_VERSION=$(curl -s https://api.github.com/repos/bitnami-labs/sealed-secrets/releases/latest | grep '"tag_name"' | cut -d'"' -f4 | tr -d 'v')
  curl -OL "https://github.com/bitnami-labs/sealed-secrets/releases/download/v${KUBESEAL_VERSION}/kubeseal-${KUBESEAL_VERSION}-linux-amd64.tar.gz"
  tar -xzf "kubeseal-${KUBESEAL_VERSION}-linux-amd64.tar.gz" kubeseal
  sudo install -m 755 kubeseal /usr/local/bin/kubeseal
fi

echo ""
echo "✓ Sealed Secrets installé"
echo ""
echo "=== Pour chiffrer un secret ==="
echo "  echo -n 'MON_MOT_DE_PASSE' | kubeseal \\"
echo "    --controller-name sealed-secrets-controller \\"
echo "    --controller-namespace kube-system \\"
echo "    --raw --namespace todo-api-dev --name todo-api-db-secret"
echo ""
echo "Copiez la valeur chiffrée dans :"
echo "  apps/todo-api/overlays/dev/secrets/sealed-secret-db.yaml"
echo "  apps/todo-api/overlays/prod/secrets/sealed-secret-db.yaml"
