################################################################################
# Fase 4 · Repositorios ECR con escaneo al subir
################################################################################
resource "aws_ecr_repository" "app" {
  for_each = toset(["api", "frontend"])

  name                 = "andes-${each.key}"
  image_tag_mutability = "MUTABLE"
  force_delete         = true # permite terraform destroy aunque haya imágenes

  image_scanning_configuration {
    scan_on_push = true
  }
}

# Conserva solo las últimas 10 imágenes (ahorra almacenamiento)
resource "aws_ecr_lifecycle_policy" "app" {
  for_each   = aws_ecr_repository.app
  repository = each.value.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Mantener las últimas 10 imágenes"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}
