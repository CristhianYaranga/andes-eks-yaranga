#!/usr/bin/env bash
# Crea el Secret de SQL Server con contraseñas aleatorias que cumplen la política
# de complejidad (mayúsculas, minúsculas, números y símbolo). NUNCA se guardan en Git.
set -euo pipefail
NS=andes-prod
kubectl get ns "$NS" >/dev/null 2>&1 || kubectl create ns "$NS"
if kubectl -n "$NS" get secret db-credentials >/dev/null 2>&1; then
  echo "El Secret db-credentials ya existe (no se regenera para no perder acceso a la BD)."
  exit 0
fi
gen() { echo "$(openssl rand -base64 32 | tr -dc 'A-Za-z0-9' | cut -c1-20)Aa1#"; }
kubectl -n "$NS" create secret generic db-credentials \
  --from-literal=MSSQL_ADMIN_USER=sa \
  --from-literal=MSSQL_SA_PASSWORD="$(gen)" \
  --from-literal=DB_USER=andes_app \
  --from-literal=DB_PASSWORD="$(gen)"
echo "Secret db-credentials creado en $NS."
echo "Para verlo (solo tú): kubectl -n $NS get secret db-credentials -o jsonpath='{.data.MSSQL_SA_PASSWORD}' | base64 -d"
