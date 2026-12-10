# Private Amazon ECR repository for EasyDeploy
resource "aws_ecr_repository" "easydeploy" {
  name                 = "easydeploy"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = false

  # Enable basic image scanning when an image is pushed.
  image_scanning_configuration {
    scan_on_push = true
  }

  # Encrypt stored images using AWS-managed AES-256 encryption.
  encryption_configuration {
    encryption_type = "AES256"
  }
}

# Automatically clean up old images.
resource "aws_ecr_lifecycle_policy" "easydeploy" {
  repository = aws_ecr_repository.easydeploy.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images older than 14 days"

        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 14
        }

        action = {
          type = "expire"
        }
      },
      {
        rulePriority = 2
        description  = "Keep the latest 20 Git-tagged images"

        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["git-"]
          countType     = "imageCountMoreThan"
          countNumber   = 20
        }

        action = {
          type = "expire"
        }
      }
    ]
  })
}

output "ecr_repository_url" {
  description = "Private ECR repository URL for EasyDeploy"
  value       = aws_ecr_repository.easydeploy.repository_url
}

output "ecr_repository_arn" {
  description = "ARN of the EasyDeploy ECR repository"
  value       = aws_ecr_repository.easydeploy.arn
}
