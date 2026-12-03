#!/usr/bin/env bash
# Reemplaza ACCOUNT_ID en los overlays por tu ID de cuenta de AWS (no es secreto).
set -euo pipefail
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
sed -i.bak "s/ACCOUNT_ID/${ACCOUNT_ID}/g" k8s/overlays/aws/kustomization.yaml k8s/overlays/aws-rds/kustomization.yaml
rm -f k8s/overlays/*/kustomization.yaml.bak
echo "Overlays apuntan a ${ACCOUNT_ID}.dkr.ecr.us-east-1.amazonaws.com"
