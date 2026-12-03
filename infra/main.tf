locals {
  cluster_name = "andes-eks-${var.apellido}"
  azs          = slice(data.aws_availability_zones.available.names, 0, 2)
}

################################################################################
# Fase 1 · VPC: 2 AZ, 2 subredes públicas + 2 privadas, IGW y UN solo NAT
################################################################################
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.21"

  name = "${local.cluster_name}-vpc"
  cidr = var.vpc_cidr
  azs  = local.azs

  public_subnets  = ["10.0.0.0/24", "10.0.1.0/24"]
  private_subnets = ["10.0.10.0/24", "10.0.11.0/24"]

  enable_nat_gateway   = true
  single_nat_gateway   = true # un solo NAT para ahorrar créditos
  enable_dns_hostnames = true
  enable_dns_support   = true

  # Etiquetas que usa el AWS Load Balancer Controller para descubrir subredes
  public_subnet_tags = {
    "kubernetes.io/role/elb" = 1
  }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = 1
  }
}

################################################################################
# Fase 2 · Clúster EKS + managed node group en subredes privadas
################################################################################
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.31"

  cluster_name    = local.cluster_name
  cluster_version = var.kubernetes_version

  cluster_endpoint_public_access = true

  # Quien ejecuta terraform (tu sesión voclabs) queda como administrador del clúster
  enable_cluster_creator_admin_permissions = true

  # Learner Lab: rol del clúster = LabRole (no se puede crear uno propio)
  create_iam_role = false
  iam_role_arn    = data.aws_iam_role.lab.arn

  # Learner Lab: sin OIDC/IRSA, sin llave KMS propia y sin log group del control plane
  enable_irsa                 = false
  create_kms_key              = false
  cluster_encryption_config   = {}
  create_cloudwatch_log_group = false
  cluster_enabled_log_types   = []

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  cluster_addons = {
    coredns    = {}
    kube-proxy = {}
    vpc-cni = {
      before_compute = true
    }
    # Fase 3 · EBS CSI driver (para el PVC de SQL Server); usa el rol del nodo (LabRole)
    aws-ebs-csi-driver = {}
    # Fase 9 · Container Insights + logs de contenedores a CloudWatch
    amazon-cloudwatch-observability = {}
  }

  eks_managed_node_groups = {
    general = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = [var.node_instance_type]
      capacity_type  = "ON_DEMAND"

      min_size     = var.node_min
      desired_size = var.node_desired
      max_size     = var.node_max

      subnet_ids = module.vpc.private_subnets

      # Learner Lab: rol de los nodos = LabRole
      create_iam_role = false
      iam_role_arn    = data.aws_iam_role.lab.arn

      labels = {
        workload = "general"
      }
    }
  }
}
