# GitOps Corp Platform — TODO-API

Environnement GitOps complet autour d'une API REST (Node.js/Express) déployée sur Kubernetes via ArgoCD, Kustomize, Argo Rollouts, Terraform Controller et Sealed Secrets.

**Team :** `corp-platform` | **Formateur :** Samuel Rohaut

---

## Architecture GitOps

```
git commit + push
       ↓
GitHub Actions (CI)
  ├─ build image Docker   (tag = 8 premiers caractères du SHA commit)
  ├─ push → docker.io/shatri/todo-api-node:<sha>
  └─ commit nouveau tag dans ce repo (kustomize edit set image)
       ↓
ArgoCD détecte le changement (polling toutes les 3 min)
       ↓
Kustomize build → manifests pour l'overlay cible
       ↓
ArgoCD apply diff → cluster Kubernetes
       ↓
Argo Rollouts gère la progression (canary → 10% → 50% → 100%)
       ↓
Cluster converge vers l'état désiré en Git
```

> **Règle critique :** la CI ne fait **jamais** `kubectl apply`. Seul ArgoCD touche le cluster.

---

## Prérequis

| Outil | Version | Vérification |
|---|---|---|
| `k3d` | 5.0+ | `k3d version` |
| `kubectl` | 1.25+ | `kubectl version --client` |
| `argocd` CLI | 2.8+ | `argocd version --client` |
| `kustomize` | 5.0+ | `kustomize version` |
| `kubeseal` | any | `kubeseal --version` |

---

## Lancer l'environnement depuis zéro

### 1. Créer le cluster k3d

```bash
k3d cluster create corp-platform \
  --port "8080:80@loadbalancer" \
  --port "8443:443@loadbalancer"
```

### 2. Installer ArgoCD

```bash
kubectl create namespace argocd
kubectl apply -n argocd \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

# Attendre que ArgoCD soit prêt
kubectl wait --for=condition=available --timeout=120s \
  deployment/argocd-server -n argocd
```

### 3. Installer Argo Rollouts

```bash
bash argocd/install-rollouts.sh
```

### 4. Installer Sealed Secrets

```bash
bash argocd/install-sealed-secrets.sh
```

### 5. Chiffrer le secret de la base de données

```bash
# Chiffrer le mot de passe pour dev
echo -n "VOTRE_MOT_DE_PASSE_DEV" | kubeseal \
  --controller-name sealed-secrets-controller \
  --controller-namespace kube-system \
  --raw --namespace todo-api-dev --name todo-api-db-secret \
  | pbcopy
# Coller la valeur dans : apps/todo-api/overlays/dev/secrets/sealed-secret-db.yaml

# Chiffrer le mot de passe pour prod
echo -n "VOTRE_MOT_DE_PASSE_PROD" | kubeseal \
  --controller-name sealed-secrets-controller \
  --controller-namespace kube-system \
  --raw --namespace todo-api-prod --name todo-api-db-secret \
  | pbcopy
# Coller la valeur dans : apps/todo-api/overlays/prod/secrets/sealed-secret-db.yaml
```

### 6. Déployer les Applications ArgoCD

```bash
kubectl apply -f argocd/applications/ -n argocd
```

### 7. Appliquer le RBAC ArgoCD

```bash
kubectl apply -f argocd/rbac/
```

### 8. Vérifier le déploiement

```bash
argocd app list
kubectl -n todo-api-dev get rollout,po,svc -l app=todo-api
kubectl -n todo-api-prod get rollout,po,svc -l app=todo-api
```

---

## Structure du repository

```
gitops-corp-platform/
├── apps/
│   └── todo-api/
│       ├── base/
│       │   ├── rollout.yaml          # Rollout CRD (remplace Deployment)
│       │   ├── service.yaml          # 3 services : todo-api / stable / canary
│       │   └── kustomization.yaml
│       └── overlays/
│           ├── dev/                  # 1 replica | namespace todo-api-dev
│           │   ├── kustomization.yaml
│           │   ├── namespace.yaml
│           │   ├── patch-replicas.yaml
│           │   └── secrets/
│           │       └── sealed-secret-db.yaml
│           └── prod/                 # 3 replicas | namespace todo-api-prod | blue/green
│               ├── kustomization.yaml
│               ├── namespace.yaml
│               ├── patch-replicas.yaml
│               ├── patch-bluegreen.yaml
│               └── secrets/
│                   └── sealed-secret-db.yaml
├── argocd/
│   ├── applications/
│   │   ├── todo-api-dev.yaml         # Application ArgoCD env dev
│   │   └── todo-api-prod.yaml        # Application ArgoCD env prod
│   ├── rbac/
│   │   └── argocd-rbac-cm.yaml       # Rôles : view / sync / override
│   ├── install-rollouts.sh
│   └── install-sealed-secrets.sh
├── infrastructure/
│   ├── terraform/
│   │   ├── main.tf                   # Namespaces + RBAC + NetworkPolicy
│   │   ├── variables.tf
│   │   └── outputs.tf
│   └── terraform-workspace.yaml      # CRD Terraform Controller (Flux TF)
└── .github/
    └── workflows/
        ├── ci.yaml                   # Build → Push → Commit tag GitOps
        └── signed-commits.yaml       # Vérifie GPG sur chaque PR
```

---

## Environnements

| Env | Namespace | Replicas | Stratégie déploiement |
|---|---|---|---|
| dev | `todo-api-dev` | 1 | Canary (base) |
| prod | `todo-api-prod` | 3 | Blue/Green |

---

## Stack technique

| Composant | Choix |
|---|---|
| Orchestration | Kubernetes via **k3d** |
| GitOps | **ArgoCD** (auto-sync, prune, selfHeal) |
| Packaging manifests | **Kustomize** (base + overlays) |
| CI | **GitHub Actions** |
| Déploiements progressifs | **Argo Rollouts** (canary + blue/green) |
| IaC | **Terraform Controller** (Flux TF) |
| Secrets | **Sealed Secrets** (Bitnami) |

---

## API Todo

**Image :** `docker.io/shatri/todo-api-node`
**Port conteneur :** `3000` | **Port service :** `80`

| Endpoint | Méthode | Description |
|---|---|---|
| `/todos` | GET | Lister toutes les tâches |
| `/todos` | POST | Créer une tâche |
| `/todos/:id` | DELETE | Supprimer une tâche |

### Tester l'API en local (dev)

```bash
kubectl port-forward svc/todo-api -n todo-api-dev 3000:80

curl http://localhost:3000/todos
curl -X POST http://localhost:3000/todos \
  -H "Content-Type: application/json" \
  -d '{"title": "Test GitOps", "completed": false}'
curl -X DELETE http://localhost:3000/todos/1
```

---

## Déploiements progressifs

### Canary (dev — stratégie par défaut)

```bash
# Observer le rollout en temps réel
kubectl argo rollouts get rollout todo-api -n todo-api-dev --watch

# Promouvoir vers l'étape suivante (10% → 50% → 100%)
kubectl argo rollouts promote todo-api -n todo-api-dev

# Rollback immédiat
kubectl argo rollouts abort todo-api -n todo-api-dev
```

### Blue/Green (prod)

```bash
# Observer le rollout
kubectl argo rollouts get rollout todo-api -n todo-api-prod --watch

# Activer la version preview (bascule blue → green)
kubectl argo rollouts promote todo-api -n todo-api-prod

# Rollback en 1 commande
kubectl argo rollouts abort todo-api -n todo-api-prod

# Dashboard Argo Rollouts
kubectl argo rollouts dashboard -n todo-api-prod
# → http://localhost:3100
```

---

## Pipeline CI → GitOps

Le pipeline `.github/workflows/ci.yaml` s'exécute à chaque push sur `main` :

1. **Build** : construit l'image Docker avec le tag `${GITHUB_SHA::8}`
2. **Push** : pousse l'image sur `docker.io/shatri/todo-api-node:<sha>`
3. **Commit** : met à jour le tag dans `apps/todo-api/overlays/prod/kustomization.yaml` via `kustomize edit set image`
4. **ArgoCD** détecte le commit → sync automatique → nouveau pod en prod

**Secrets GitHub à configurer** dans `Settings → Secrets and variables → Actions` :

| Secret | Description |
|---|---|
| `DOCKER_USERNAME` | Login Docker Hub |
| `DOCKER_PASSWORD` | Token Docker Hub (lecture + écriture) |
| `GITOPS_TOKEN` | Personal Access Token GitHub (scope `repo`) |

---

## Infrastructure as Code (Terraform)

Les namespaces, RBAC et NetworkPolicies sont gérés en Terraform via le Flux TF Controller.

```bash
# Appliquer le Terraform Workspace CRD (une seule fois)
kubectl apply -f infrastructure/terraform-workspace.yaml

# Le contrôleur planifie et applique automatiquement à chaque commit .tf
# Vérifier l'état
kubectl get terraform -n flux-system
kubectl describe terraform corp-platform-infra -n flux-system
```

> Le state Terraform est stocké dans un Kubernetes Secret géré par le contrôleur.
> **Ne jamais exécuter `terraform apply` localement.**

---

## Sécurité

### Sealed Secrets

Les secrets en base de données sont chiffrés avec `kubeseal` avant d'être committés.
Le fichier `apps/todo-api/overlays/*/secrets/sealed-secret-db.yaml` contient la valeur chiffrée.
Le contrôleur Sealed Secrets dans `kube-system` les déchiffre automatiquement lors du déploiement.

### RBAC ArgoCD

| Rôle | Peut faire |
|---|---|
| `view` | Consulter les apps, lire les logs |
| `sync` | Déclencher un sync |
| `override` | Forcer un sync, gérer les actions Rollout |
| `admin` | Accès complet |

```bash
# Vérifier la config RBAC
kubectl get configmap argocd-rbac-cm -n argocd -o yaml
```

### Signed Commits

Chaque PR sur `main` est vérifiée par `.github/workflows/signed-commits.yaml`.
Les commits non signés GPG sont rejetés.

```bash
# Activer la signature GPG sur ce repo
git config commit.gpgsign true
git config user.signingkey <ID_CLE_GPG>
```

---

## Accès aux interfaces

| Interface | Commande | URL |
|---|---|---|
| ArgoCD UI | `kubectl port-forward svc/argocd-server -n argocd 8080:443` | https://localhost:8080 |
| Todo API (dev) | `kubectl port-forward svc/todo-api -n todo-api-dev 3000:80` | http://localhost:3000 |
| Todo API (prod) | `kubectl port-forward svc/todo-api -n todo-api-prod 3001:80` | http://localhost:3001 |
| Rollouts Dashboard | `kubectl argo rollouts dashboard -n todo-api-prod` | http://localhost:3100 |

```bash
# Mot de passe admin ArgoCD
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath="{.data.password}" | base64 -d && echo
```

---

## Commandes fréquentes

### Kustomize (validation sans cluster)

```bash
kubectl kustomize apps/todo-api/overlays/dev
kubectl kustomize apps/todo-api/overlays/prod
```

### ArgoCD

```bash
argocd app list
argocd app get todo-api-dev
argocd app get todo-api-prod
argocd app sync todo-api-dev
argocd app sync todo-api-prod
```

### Vérification cluster

```bash
kubectl -n todo-api-dev  get rollout,po,svc -l app=todo-api
kubectl -n todo-api-prod get rollout,po,svc -l app=todo-api
```

### Dépannage

```bash
# Logs de l'app
kubectl -n todo-api-dev logs deploy/todo-api -c todo-api --tail=100

# Événements du namespace
kubectl -n todo-api-prod get events --sort-by='.lastTimestamp'

# App OutOfSync
argocd app sync todo-api-prod --force

# Pod en CrashLoop : vérifier les probes et le montage /tmp
kubectl -n todo-api-prod describe pod -l app=todo-api
```

### Nettoyage complet

```bash
argocd app delete todo-api-dev --yes
argocd app delete todo-api-prod --yes
kubectl delete ns todo-api-dev todo-api-prod
k3d cluster delete corp-platform
```

---

## Points clés (expert)

- **Immutabilité :** ne jamais `kubectl edit` ou `kubectl apply` manuellement en prod.
- **Tags versionnés :** jamais de `:latest` en prod — toujours le SHA du commit.
- **Auto-healing :** ArgoCD détecte et corrige tout drift entre Git et le cluster.
- **Rollback :** `kubectl argo rollouts abort` ramène instantanément à la version stable.
- **Secrets :** aucun credential en clair dans Git — uniquement des `SealedSecret` chiffrés.
- **IaC :** toute modification d'infrastructure passe par Git → Terraform Controller.

---

## Audit de déploiement

### Cluster Argo CD — vue d'ensemble

![Vue d'ensemble de la santé du cluster](./images/node1.png)|![Vue d'ensemble de la santé du cluster](./images/node2.png)|
![Vue d'ensemble de la santé du cluster](./images/node3.png)

*Tableau de bord Argo CD : 100% des applications Healthy et Synced.*

### État CLI ArgoCD

![Analyse CLI ArgoCD](./images/node4.png)

*Détails de l'application via `argocd app get`.*

### Port-Forward actif

![Flux Port-Forward](./images/node5.png)

*Tunnel actif vers `argocd-server` et `todo-api`.*

### Validation API

![API Welcome](./images/node6.png)

*Endpoint `/` — réponse 200 OK.*

![API Data](./images/node7.png)

*Endpoint `/todos` — données persistées.*
