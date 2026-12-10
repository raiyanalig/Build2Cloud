# Use the default VPC in the selected AWS region
data "aws_vpc" "default" {
  default = true
}

# Security group for EasyDeploy EC2 instance
resource "aws_security_group" "easydeploy" {
  name        = "${lower(var.project_name)}-${var.environment}-sg"
  description = "Security group for EasyDeploy application"
  vpc_id      = data.aws_vpc.default.id

  # SSH access - restricted to your public IP
  ingress {
    description = "SSH access from trusted IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ssh_allowed_cidr]
  }

  # HTTP access
  ingress {
    description = "HTTP web traffic"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # HTTPS access
  ingress {
    description = "HTTPS secure web traffic"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Allow outbound traffic
  egress {
    description = "Allow outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${lower(var.project_name)}-${var.environment}-sg"
  }
}