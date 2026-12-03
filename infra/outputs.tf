output "region" {
  value = var.region
}

output "cluster_name" {
  value = module.eks.cluster_name
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "kubeconfig_command" {
  value = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}

output "ecr_registry" {
  value = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.region}.amazonaws.com"
}

output "ecr_repositories" {
  value = { for k, r in aws_ecr_repository.app : k => r.repository_url }
}

output "lab_role_arn" {
  description = "Rol pre-creado del Learner Lab usado por el clúster y los nodos"
  value       = data.aws_iam_role.lab.arn
}

output "rds_endpoint" {
  value = var.enable_rds ? aws_db_instance.this[0].address : null
}

output "rds_secret_arn" {
  value = var.enable_rds ? aws_db_instance.this[0].master_user_secret[0].secret_arn : null
}
