# Project Bedrock root module outputs (non-sensitive, exported to grading.json)
output "region" {
  description = "AWS region for Project Bedrock."
  value       = var.aws_region
}

output "cluster_name" {
  description = "Amazon EKS cluster name."
  value       = aws_eks_cluster.bedrock.name
}

output "cluster_endpoint" {
  description = "Amazon EKS cluster API server endpoint."
  value       = aws_eks_cluster.bedrock.endpoint
}

output "vpc_id" {
  description = "ID of project-bedrock-vpc."
  value       = aws_vpc.bedrock.id
}

output "ecr_repository_prefix" {
  description = "ECR repository prefix for Online Boutique images."
  value       = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com/project-bedrock"
}

output "redis_endpoint" {
  description = "ElastiCache Redis primary node address."
  value       = aws_elasticache_cluster.cart_redis.cache_nodes[0].address
}

output "redis_secret_name" {
  description = "Secrets Manager secret name storing the Redis connection string."
  value       = aws_secretsmanager_secret.cart_redis.name
}

output "github_actions_role_arn" {
  description = "IAM role ARN assumed by GitHub Actions via OIDC."
  value       = aws_iam_role.github_actions.arn
}
