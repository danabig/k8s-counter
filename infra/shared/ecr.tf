# ECR: a private Docker registry. CI pushes the app image here, tagged with
# the git commit, and both environments pull the same image.

resource "aws_ecr_repository" "app" {
  name = "k8s-counter"

  # MUTABLE lets a tag be pushed again. CI only pushes commit tags, which
  # never change; a real team would often set IMMUTABLE.
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true # free basic scan for known vulnerabilities
  }

  # Lets "terraform destroy" remove the repo even with images in it. CI
  # rebuilds them, so tearing down the cluster loses nothing important.
  force_delete = true
}

# Keep the newest 20 images and delete older ones, so storage stays near zero.
resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the last 20 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 20
      }
      action = { type = "expire" }
    }]
  })
}
