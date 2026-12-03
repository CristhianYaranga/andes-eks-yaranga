variable "region" {
  description = "Región de AWS"
  type        = string
  default     = "us-east-1"
}

variable "alumno" {
  description = "Etiqueta Alumno=<apellido-nombre>"
  type        = string
}

variable "apellido" {
  description = "Tu apellido en minúsculas, sin tildes (para nombrar el clúster andes-eks-<apellido>)"
  type        = string
}

variable "kubernetes_version" {
  description = "Versión de Kubernetes con soporte ESTÁNDAR vigente en EKS (verifícala con: aws eks describe-cluster-versions --default-only)"
  type        = string
  default     = "1.36"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "node_instance_type" {
  description = "c7i-flex.large (4 GiB) recomendado: SQL Server necesita 2 GB. Si tu Learner Lab no lo permite, consulta al docente."
  type        = string
  default     = "c7i-flex.large"
}

variable "node_min" {
  type    = number
  default = 1
}

variable "node_desired" {
  type    = number
  default = 2
}

variable "node_max" {
  type    = number
  default = 3
}

variable "app_namespace" {
  type    = string
  default = "andes-prod"
}

variable "enable_rds" {
  description = "Bonificación: crear SQL Server Express en Amazon RDS (credenciales en Secrets Manager)"
  type        = bool
  default     = false
}
