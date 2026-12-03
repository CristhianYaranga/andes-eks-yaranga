terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.95"
    }
  }

  # Estado local por defecto (terraform.tfstate está en .gitignore).
  # Opcional: estado remoto en S3 (crea el bucket antes, a mano o con otro stack).
  # backend "s3" {
  #   bucket       = "andes-ap7-tfstate-<apellido>"
  #   key          = "eks/terraform.tfstate"
  #   region       = "us-east-1"
  #   use_lockfile = true
  # }
}

provider "aws" {
  region = var.region

  # Etiquetas obligatorias en TODOS los recursos
  default_tags {
    tags = {
      Proyecto = "AP7"
      Alumno   = var.alumno
    }
  }
}

data "aws_caller_identity" "current" {}
data "aws_availability_zones" "available" {
  state = "available"
}
