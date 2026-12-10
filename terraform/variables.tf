# AWS deployment region
variable "aws_region" {
  description = "AWS region for EasyDeploy infrastructure"
  type        = string
  default     = "ap-southeast-2"
}

# Project name
variable "project_name" {
  description = "Name of the project"
  type        = string
  default     = "EasyDeploy"
}

# Deployment environment
variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "dev"
}

# EC2 instance type
variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"
}

# SSH access restriction
variable "ssh_allowed_cidr" {
  description = "Your public IPv4 address with /32 for SSH access"
  type        = string

  validation {
    condition     = can(cidrnetmask(var.ssh_allowed_cidr))
    error_message = "Provide a valid IPv4 CIDR, such as 203.0.113.10/32."
  }
}

# Existing AWS EC2 key pair name
variable "key_pair_name" {
  description = "Name of the EC2 SSH key pair"
  type        = string
}