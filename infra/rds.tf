################################################################################
# BONIFICACIÓN (+1): SQL Server Express en Amazon RDS, subredes privadas,
# contraseña maestra gestionada por AWS Secrets Manager.
# Se activa con enable_rds = true en terraform.tfvars.
################################################################################
resource "aws_db_subnet_group" "this" {
  count      = var.enable_rds ? 1 : 0
  name       = "${local.cluster_name}-db"
  subnet_ids = module.vpc.private_subnets
}

resource "aws_security_group" "rds" {
  count       = var.enable_rds ? 1 : 0
  name        = "${local.cluster_name}-rds"
  description = "SQL Server solo desde los nodos de EKS"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description     = "SQL Server desde nodos EKS"
    from_port       = 1433
    to_port         = 1433
    protocol        = "tcp"
    security_groups = [module.eks.node_security_group_id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_db_instance" "this" {
  count = var.enable_rds ? 1 : 0

  identifier     = "${local.cluster_name}-mssql"
  engine         = "sqlserver-ex" # Express Edition (licencia incluida)
  license_model  = "license-included"
  instance_class = "db.t3.micro" # Express admite db.t3.micro

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  # En SQL Server, RDS no crea la base de datos (db_name no se admite):
  # la crea el Job mssql-init de Kubernetes.
  username                    = "andes_admin"
  manage_master_user_password = true # AWS genera la contraseña y la guarda en Secrets Manager

  db_subnet_group_name   = aws_db_subnet_group.this[0].name
  vpc_security_group_ids = [aws_security_group.rds[0].id]
  publicly_accessible    = false
  multi_az               = false

  backup_retention_period = 0
  skip_final_snapshot     = true
  deletion_protection     = false
  apply_immediately       = true
}
