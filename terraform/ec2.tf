# Find the latest official Ubuntu 24.04 LTS AMI
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }
}

# Find available subnets in the default VPC
data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# Create EasyDeploy EC2 instance
resource "aws_instance" "easydeploy" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = var.instance_type

  subnet_id = sort(data.aws_subnets.default.ids)[0]

  vpc_security_group_ids = [
    aws_security_group.easydeploy.id
  ]

  key_name                    = var.key_pair_name
  iam_instance_profile        = aws_iam_instance_profile.easydeploy.name
  associate_public_ip_address = true

  # Require IMDSv2 for improved instance metadata security
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # Encrypted root storage
  root_block_device {
    volume_size           = 20
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  tags = {
    Name = "${lower(var.project_name)}-${var.environment}-server"
  }

  # Preserve the existing EC2 instance when a newer AMI is published.
  lifecycle {
    ignore_changes = [ami]
  }
}
