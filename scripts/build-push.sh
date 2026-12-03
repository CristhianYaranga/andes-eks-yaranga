#!/usr/bin/env bash
# Uso: ./scripts/build-push.sh api v1.0.0   |   ./scripts/build-push.sh frontend v1.0.0
set -euo pipefail
APP="$1"; TAG="$2"; REGION="${AWS_REGION:-us-east-1}"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
REGISTRY="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com"
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$REGISTRY"
# --platform: los nodos c7i-flex/t3 son x86_64 (importante si construyes en Mac con chip M)
docker build --platform linux/amd64 --build-arg APP_VERSION="${TAG#v}" \
  -t "${REGISTRY}/andes-${APP}:${TAG}" "apps/${APP}"
docker push "${REGISTRY}/andes-${APP}:${TAG}"
aws ecr describe-image-scan-findings --repository-name "andes-${APP}" --image-id imageTag="$TAG" \
  --region "$REGION" --query 'imageScanFindings.findingSeverityCounts' || true
