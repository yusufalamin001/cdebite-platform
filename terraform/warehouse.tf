# Default VPC and its subnets (no custom network needed for this project)
data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# Only your IP can reach the warehouse on the Redshift port
resource "aws_security_group" "redshift" {
  name        = "${var.project}-redshift-${var.environment}"
  description = "Allow Redshift access from the project owner IP only"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "Redshift from allowed IP"
    from_port   = 5439
    to_port     = 5439
    protocol    = "tcp"
    cidr_blocks = [var.allowed_ip_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# Storage side: database, admin user, attached IAM role
resource "aws_redshiftserverless_namespace" "main" {
  namespace_name        = "${var.project}-${var.environment}"
  db_name               = "cdebite"
  admin_username        = "admin_user"
  manage_admin_password = true
  iam_roles             = [aws_iam_role.redshift.arn]
  default_iam_role_arn  = aws_iam_role.redshift.arn
}

# Compute side: capacity and networking
resource "aws_redshiftserverless_workgroup" "main" {
  namespace_name      = aws_redshiftserverless_namespace.main.namespace_name
  workgroup_name      = "${var.project}-${var.environment}"
  base_capacity       = var.redshift_base_capacity
  max_capacity        = var.redshift_max_capacity
  subnet_ids          = data.aws_subnets.default.ids
  security_group_ids  = [aws_security_group.redshift.id]
  publicly_accessible = true
}

# Usage tracking: records a breach of the weekly limit but does not stop compute
resource "aws_redshiftserverless_usage_limit" "compute" {
  resource_arn  = aws_redshiftserverless_workgroup.main.arn
  usage_type    = "serverless-compute"
  amount        = var.redshift_usage_limit_rpu_hours
  period        = "weekly"
  breach_action = "log"
}

