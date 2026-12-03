#!/usr/bin/env bash
# Fase 3: metrics-server y AWS Load Balancer Controller con Helm.
# Learner Lab: sin IRSA; el controlador usa los permisos de LabRole (rol de los nodos)
set -euo pipefail
cd "$(dirname "$0")/../infra"
CLUSTER="$(terraform output -raw cluster_name)"
REGION="$(terraform output -raw region)"
VPC_ID="$(terraform output -raw vpc_id)"

helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/
helm repo add eks https://aws.github.io/eks-charts
helm repo update

helm upgrade --install metrics-server metrics-server/metrics-server -n kube-system

helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller -n kube-system \
  --set clusterName="$CLUSTER" \
  --set region="$REGION" \
  --set vpcId="$VPC_ID" \
  --set serviceAccount.create=true \
  --set serviceAccount.name=aws-load-balancer-controller

kubectl -n kube-system rollout status deploy/aws-load-balancer-controller --timeout=180s
kubectl -n kube-system rollout status deploy/metrics-server --timeout=180s
