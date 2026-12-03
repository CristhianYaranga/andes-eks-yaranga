#!/usr/bin/env bash
# Crea TODO el ambiente desde cero con un solo comando (~25-30 min):
# VPC + EKS + ECR (Terraform) -> kubectl -> addons -> imágenes -> SQL Server + API + frontend + ALB
set -euo pipefail
cd "$(dirname "$0")/.."
START=$(date +%s)

echo "== 0. Verificando credenciales de AWS"
aws sts get-caller-identity >/dev/null || { echo "Credenciales vencidas: copia de nuevo 'AWS Details > AWS CLI' a ~/.aws/credentials"; exit 1; }

echo "== 1. Terraform: VPC, clúster EKS, nodos y ECR (15-20 min)"
terraform -chdir=infra init -input=false >/dev/null
terraform -chdir=infra apply -auto-approve -input=false

echo "== 2. Conectando kubectl al clúster"
eval "$(terraform -chdir=infra output -raw kubeconfig_command)"
kubectl wait --for=condition=Ready nodes --all --timeout=300s
kubectl get nodes -o wide

echo "== 3. Complementos: metrics-server y AWS Load Balancer Controller"
./scripts/install-addons.sh

echo "== 4. Imágenes en ECR (v1.0.0)"
./scripts/build-push.sh api v1.0.0
./scripts/build-push.sh frontend v1.0.0

echo "== 5. Base de datos y aplicación"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
# Escribe el ID de cuenta en el overlay (funciona aunque el lab cambie de cuenta)
sed -i.bak -E "s#newName: [^ ]+\.dkr\.ecr\.us-east-1\.amazonaws\.com/#newName: ${ACCOUNT_ID}.dkr.ecr.us-east-1.amazonaws.com/#; s#newName: ACCOUNT_ID\.dkr#newName: ${ACCOUNT_ID}.dkr#" k8s/overlays/aws/kustomization.yaml
rm -f k8s/overlays/aws/kustomization.yaml.bak
./scripts/create-db-secret.sh
kubectl apply -k k8s/overlays/aws
echo "Esperando a SQL Server (2-4 min la primera vez)..."
kubectl -n andes-prod rollout status statefulset/mssql --timeout=600s
kubectl -n andes-prod wait --for=condition=complete job/mssql-init --timeout=600s
kubectl -n andes-prod rollout status deploy/api --timeout=300s
kubectl -n andes-prod rollout status deploy/frontend --timeout=300s

echo "== 6. Esperando la URL del ALB"
for i in $(seq 1 60); do
  HOST="$(kubectl -n andes-prod get ingress andes -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || true)"
  [ -n "$HOST" ] && break
  sleep 10
done

MIN=$(( ($(date +%s) - START) / 60 ))
echo
echo "============================================================"
echo " LISTO en ${MIN} minutos"
echo " Tienda:  http://${HOST:-<aún sin ALB, revisa: kubectl -n andes-prod get ingress>}"
echo " API:     http://${HOST:-...}/api/products"
echo " (el DNS del ALB puede tardar 2-3 min más en responder)"
echo " Para usarlo en otros comandos:  export ALB=http://${HOST:-}"
echo " Al terminar la sesión:  ./scripts/destroy.sh"
echo "============================================================"
