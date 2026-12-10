# EC2 instance ID
output "instance_id" {
  description = "ID of the EasyDeploy EC2 instance"
  value       = aws_instance.easydeploy.id
}

# EC2 public IP
output "public_ip" {
  description = "Public IPv4 address of EasyDeploy EC2"
  value       = aws_instance.easydeploy.public_ip
}

# EC2 public DNS
output "public_dns" {
  description = "Public DNS of EasyDeploy EC2"
  value       = aws_instance.easydeploy.public_dns
}

# Security group ID
output "security_group_id" {
  description = "Security group ID for EasyDeploy"
  value       = aws_security_group.easydeploy.id
}