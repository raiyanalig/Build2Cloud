# Allow EC2 to assume this role.
resource "aws_iam_role" "easydeploy_ec2" {
  name = "easydeploy-ec2-ecr-pull-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })
}

# Allow EC2 to authenticate and pull images
# only from the EasyDeploy ECR repository.
resource "aws_iam_role_policy" "easydeploy_ecr_pull" {
  name = "easydeploy-ecr-pull"
  role = aws_iam_role.easydeploy_ec2.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ECRAuthentication"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid    = "PullEasyDeployImages"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage"
        ]
        Resource = aws_ecr_repository.easydeploy.arn
      }
    ]
  })
}

# Instance profile used by the EasyDeploy EC2 instance.
resource "aws_iam_instance_profile" "easydeploy" {
  name = "easydeploy-ec2-instance-profile"
  role = aws_iam_role.easydeploy_ec2.name
}
