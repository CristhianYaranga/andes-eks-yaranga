################################################################################
# AWS Academy Learner Lab: NO se pueden crear roles IAM ni proveedores OIDC.
# Se reutiliza el rol pre-creado "LabRole" para el clúster y para los nodos.
# Consecuencia: no hay IRSA; el Load Balancer Controller y el EBS CSI driver
# usan los permisos del rol del nodo (LabRole). Explícalo en el informe.
################################################################################
data "aws_iam_role" "lab" {
  name = "LabRole"
}
