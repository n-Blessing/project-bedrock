variable "use_emulator" {
  description = "When true, route AWS API calls to the local AWS Emulator on https://127.0.0.1:9297."
  type        = bool
  default     = false
}

variable "aws_region" {
  description = "AWS region for Project Bedrock resources."
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "CIDR block for project-bedrock-vpc."
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "Availability zones for public and private subnets."
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for the two public subnets."
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for the two private subnets."
  type        = list(string)
  default     = ["10.0.10.0/24", "10.0.20.0/24"]
}

variable "cluster_name" {
  description = "Amazon EKS cluster name."
  type        = string
  default     = "project-bedrock-cluster"
}

variable "cluster_version" {
  description = "Amazon EKS Kubernetes version (standard support)."
  type        = string
  default     = "1.37"
}

variable "github_repository" {
  description = "GitHub repository (owner/repo) allowed to assume the GitHub Actions OIDC role."
  type        = string
  default     = "n-Blessing/project-bedrock"
}

variable "budget_alert_email" {
  description = "Email address for the bedrock-budget 80% spend alert."
  type        = string
  default     = "blessingnmr5@gmail.com"
}
