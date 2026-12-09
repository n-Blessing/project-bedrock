resource "aws_elasticache_subnet_group" "bedrock" {
  name        = "bedrock-cache-subnets"
  description = "Private subnets for Project Bedrock ElastiCache Redis"
  subnet_ids  = aws_subnet.private[*].id
}

resource "aws_security_group" "bedrock_cache" {
  name        = "bedrock-cache-sg"
  description = "Allow Redis TCP 6379 from VPC CIDR only"
  vpc_id      = aws_vpc.bedrock.id

  ingress {
    description = "Redis from VPC"
    from_port   = 6379
    to_port     = 6379
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    description = "Allow outbound traffic within VPC"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.vpc_cidr]
  }

  tags = {
    Name = "bedrock-cache-sg"
  }
}

resource "aws_elasticache_cluster" "cart_redis" {
  cluster_id                 = "bedrock-cart-redis"
  engine                     = "redis"
  node_type                  = "cache.t4g.micro"
  num_cache_nodes            = 1
  subnet_group_name          = aws_elasticache_subnet_group.bedrock.name
  security_group_ids         = [aws_security_group.bedrock_cache.id]
  transit_encryption_enabled = false
  # Do not set port explicitly: AWS defaults to 6379 and the AWS Emulator assigns a random port.
}
