#!/usr/bin/env bash
# BONIFICACIÓN RDS: lee el usuario y la contraseña maestros desde AWS Secrets Manager,
# genera la contraseña del usuario de aplicación y crea el Secret de Kubernetes.
set -euo pipefail
cd "$(dirname "$0")/.."
SECRET_ARN="$(terraform -chdir=infra output -raw rds_secret_arn)"
ENDPOINT="$(terraform -chdir=infra output -raw rds_endpoint)"
JSON="$(aws secretsmanager get-secret-value --secret-id "$SECRET_ARN" --query SecretString --output text)"
ADMIN_USER="$(echo "$JSON" | python3 -c 'import sys,json;print(json.load(sys.stdin)["username"])')"
ADMIN_PASS="$(echo "$JSON" | python3 -c 'import sys,json;print(json.load(sys.stdin)["password"])')"
APP_PASS="$(openssl rand -base64 32 | tr -dc 'A-Za-z0-9' | cut -c1-20)Aa1#"
kubectl get ns andes-prod >/dev/null 2>&1 || kubectl create ns andes-prod
kubectl -n andes-prod create secret generic db-credentials \
  --from-literal=MSSQL_ADMIN_USER="$ADMIN_USER" \
  --from-literal=MSSQL_SA_PASSWORD="$ADMIN_PASS" \
  --from-literal=DB_USER=andes_app \
  --from-literal=DB_PASSWORD="$APP_PASS" \
  --dry-run=client -o yaml | kubectl apply -f -
sed -i.bak "s/RDS_ENDPOINT/${ENDPOINT}/" k8s/overlays/aws-rds/kustomization.yaml && rm -f k8s/overlays/aws-rds/kustomization.yaml.bak
echo "Listo. Despliega con: kubectl apply -k k8s/overlays/aws-rds"
