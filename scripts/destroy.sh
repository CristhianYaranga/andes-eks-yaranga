#!/usr/bin/env bash
# Fase 9: destrucción ordenada. Primero lo que crea Kubernetes en AWS (ALB, EBS),
# después Terraform. Si haces terraform destroy directo, el ALB y el EBS quedan huérfanos.
set -uo pipefail
cd "$(dirname "$0")/.."
REGION="${AWS_REGION:-us-east-1}"

echo ">> 1. Borrando Ingress (el LB Controller elimina el ALB)"
kubectl delete ingress --all -n andes-prod --wait=true --timeout=180s
echo ">> 2. Borrando namespace (PVC -> se elimina el volumen EBS)"
kubectl delete ns andes-prod --wait=true --timeout=300s
echo ">> 3. Esperando 60 s a que AWS libere ALB y ENIs..."
sleep 60
helm uninstall aws-load-balancer-controller -n kube-system || true

echo ">> 4. terraform destroy"
terraform -chdir=infra destroy -auto-approve

echo ">> 5. Verificación de huérfanos (todo debe salir vacío)"
echo "ALB:";         aws elbv2 describe-load-balancers --region "$REGION" --query 'LoadBalancers[].LoadBalancerName' --output text
echo "NAT activos:"; aws ec2 describe-nat-gateways --region "$REGION" --filter Name=state,Values=available,pending --query 'NatGateways[].NatGatewayId' --output text
echo "EBS libres:";  aws ec2 describe-volumes --region "$REGION" --filters Name=status,Values=available --query 'Volumes[].VolumeId' --output text
echo "EKS:";         aws eks list-clusters --region "$REGION" --query clusters --output text
echo "EIP:";         aws ec2 describe-addresses --region "$REGION" --query 'Addresses[].PublicIp' --output text
