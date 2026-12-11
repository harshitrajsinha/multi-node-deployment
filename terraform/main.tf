# Local variables for tags
locals {
  common_tags = {
    Project     = "social-media-app"
    Environment = "development"
    ManagedBy   = "Terraform"
  }
}

# ------------------------------------------------------------------------------
# Data Sources
# ------------------------------------------------------------------------------

# Key Pair Data Source
data "aws_key_pair" "social_app_kp" {
  key_name = "social-app-kp"
}

# AMI Data Source
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-20261017"]
  }
}

# IAM Instance Profile Data Source
data "aws_iam_instance_profile" "read_secretmanager" {
  name = "read-secretmanager"
}

# ------------------------------------------------------------------------------
# VPC Module
# ------------------------------------------------------------------------------

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = "social-app-vpc"
  cidr = var.vpc_cidr

  azs            = var.availability_zones
  public_subnets = var.public_subnets

  map_public_ip_on_launch = var.vpc_public_ip

  tags = merge(
    local.common_tags,
    {
      Name = "social-app-vpc"
    }
  )
}

# ------------------------------------------------------------------------------
# Security Group Modules
# ------------------------------------------------------------------------------

# Common Security Group: SSH and Internet
resource "aws_security_group" "sg_ssh_and_internet" {
  name        = "ssh-and-internet"
  description = "Allows incoming traffic from 22 and outgoing traffic to 80, 443"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description      = "SSH"
    from_port        = 22
    to_port          = 22
    protocol         = "tcp"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = []
  }

  egress {
    description      = "HTTP"
    from_port        = 80
    to_port          = 80
    protocol         = "tcp"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = []
  }

  egress {
    description      = "HTTPS"
    from_port        = 443
    to_port          = 443
    protocol         = "tcp"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = []
  }

  tags = merge(
    local.common_tags,
    {
      Name = "ssh-internet-sg"
    }
  )
}

# Monitoring Security Group
resource "aws_security_group" "sg_monitoring" {
  name        = "social-app-monitoring-sg"
  description = "Allows incoming traffic from 8080, 4317 and 4318 and no outgoing traffic"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description      = "App Monitoring"
    from_port        = 8080
    to_port          = 8080
    protocol         = "tcp"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = []
  }

  tags = merge(
    local.common_tags,
    {
      Name = "social-app-monitoring-sg"
    }
  )
}

# Database Security Group
resource "aws_security_group" "sg_db" {
  name        = "social-app-db-sg"
  description = "Allows incoming traffic from 5432 and outgoing traffic to 4317, 4318"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description      = "PostgreSQL"
    from_port        = 5432
    to_port          = 5432
    protocol         = "tcp"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = []
  }

  egress {
    description     = "OTLP gRPC Outgoing"
    from_port       = 4317
    to_port         = 4317
    protocol        = "tcp"
    security_groups = [aws_security_group.sg_monitoring.id]
  }

  egress {
    description     = "OTLP HTTP Outgoing"
    from_port       = 4318
    to_port         = 4318
    protocol        = "tcp"
    security_groups = [aws_security_group.sg_monitoring.id]
  }

  tags = merge(
    local.common_tags,
    {
      Name = "social-app-db-sg"
    }
  )
}

# App Security Group
resource "aws_security_group" "sg_app" {
  name        = "social-app-app-sg"
  description = "Allows incoming traffic from 8000 from ALB and outgoing traffic to 4317, 4318, 5432"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description     = "App Port from ALB"
    from_port       = 8000
    to_port         = 8000
    protocol        = "tcp"
    security_groups = [aws_security_group.sg_alb.id]
  }

  egress {
    description     = "OTLP gRPC Outgoing"
    from_port       = 4317
    to_port         = 4317
    protocol        = "tcp"
    security_groups = [aws_security_group.sg_monitoring.id]
  }

  egress {
    description     = "OTLP HTTP Outgoing"
    from_port       = 4318
    to_port         = 4318
    protocol        = "tcp"
    security_groups = [aws_security_group.sg_monitoring.id]
  }

  egress {
    description     = "PostgreSQL Outgoing"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.sg_db.id]
  }

  tags = merge(
    local.common_tags,
    {
      Name = "social-app-app-sg"
    }
  )
}

# ALB Security Group
resource "aws_security_group" "sg_alb" {
  name        = "social-app-alb-sg"
  description = "Allows incoming traffic from 80 and 443 from internet and outgoing traffic to 8000"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description      = "HTTP"
    from_port        = 80
    to_port          = 80
    protocol         = "tcp"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = []
  }

  ingress {
    description      = "HTTPS"
    from_port        = 443
    to_port          = 443
    protocol         = "tcp"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = []
  }

  tags = merge(
    local.common_tags,
    {
      Name = "social-app-alb-sg"
    }
  )
}

# ------------------------------------------------------------------------------
# Security Group Rules (Standalone to avoid cyclic dependencies)
# ------------------------------------------------------------------------------

resource "aws_vpc_security_group_ingress_rule" "monitoring_otlp_grpc_db" {
  security_group_id            = aws_security_group.sg_monitoring.id
  referenced_security_group_id = aws_security_group.sg_db.id
  from_port                    = 4317
  to_port                      = 4317
  ip_protocol                  = "tcp"
  description                  = "OTLP gRPC from DB Server"
}

resource "aws_vpc_security_group_ingress_rule" "monitoring_otlp_http_db" {
  security_group_id            = aws_security_group.sg_monitoring.id
  referenced_security_group_id = aws_security_group.sg_db.id
  from_port                    = 4318
  to_port                      = 4318
  ip_protocol                  = "tcp"
  description                  = "OTLP HTTP from DB Server"
}

resource "aws_vpc_security_group_ingress_rule" "monitoring_otlp_grpc_app" {
  security_group_id            = aws_security_group.sg_monitoring.id
  referenced_security_group_id = aws_security_group.sg_app.id
  from_port                    = 4317
  to_port                      = 4317
  ip_protocol                  = "tcp"
  description                  = "OTLP gRPC from App Server"
}

resource "aws_vpc_security_group_ingress_rule" "monitoring_otlp_http_app" {
  security_group_id            = aws_security_group.sg_monitoring.id
  referenced_security_group_id = aws_security_group.sg_app.id
  from_port                    = 4318
  to_port                      = 4318
  ip_protocol                  = "tcp"
  description                  = "OTLP HTTP from App Server"
}

resource "aws_vpc_security_group_egress_rule" "alb_to_app" {
  security_group_id            = aws_security_group.sg_alb.id
  referenced_security_group_id = aws_security_group.sg_app.id
  from_port                    = 8000
  to_port                      = 8000
  ip_protocol                  = "tcp"
  description                  = "App Port to App SG"
}

# ------------------------------------------------------------------------------
# EC2 Instances
# ------------------------------------------------------------------------------

# Monitoring Server Instance
module "ec2_monitoring" {
  source  = "terraform-aws-modules/ec2-instance/aws"
  version = "~> 6.0"

  name = "social-app-monitoring"

  instance_type = var.monitoring_server_type
  key_name      = data.aws_key_pair.social_app_kp.key_name
  ami           = data.aws_ami.ubuntu.id

  availability_zone = "us-east-1a"
  subnet_id         = module.vpc.public_subnets[0] # us-east-1a subnet (12.12.1.0/24)

  create_security_group = false
  vpc_security_group_ids = [
    aws_security_group.sg_ssh_and_internet.id,
    aws_security_group.sg_monitoring.id
  ]
  associate_public_ip_address = true

  root_block_device = {
    type                  = "gp3"
    size                  = var.monitoring_server_storage
    delete_on_termination = true
  }

  user_data_base64 = base64encode(file("${path.module}/social-app-monitoring.sh"))

  tags = merge(local.common_tags, {
    Name = "social-app-monitoring"
  })
}

# Database Server Instance
module "ec2_db" {
  source  = "terraform-aws-modules/ec2-instance/aws"
  version = "~> 6.0"

  name = "social-app-db"

  instance_type        = var.db_server_type
  key_name             = data.aws_key_pair.social_app_kp.key_name
  ami                  = data.aws_ami.ubuntu.id
  iam_instance_profile = data.aws_iam_instance_profile.read_secretmanager.name

  availability_zone = "us-east-1b"
  subnet_id         = module.vpc.public_subnets[1] # us-east-1b subnet (12.12.2.0/24)

  create_security_group = false
  vpc_security_group_ids = [
    aws_security_group.sg_ssh_and_internet.id,
    aws_security_group.sg_db.id
  ]
  associate_public_ip_address = true

  root_block_device = {
    type                  = "gp3"
    size                  = var.db_server_storage
    delete_on_termination = true
  }

  user_data_base64 = base64encode(templatefile("${path.module}/social-app-db.sh.tpl", {
    monitoring_server_ip = module.ec2_monitoring.private_ip
    aws_region           = var.aws_region
  }))

  tags = merge(local.common_tags, {
    Name = "social-app-db"
  })
}

/*
# App Server Instance
module "ec2_app" {
  source  = "terraform-aws-modules/ec2-instance/aws"
  version = "~> 6.0"

  name = "social-app-app"

  instance_type        = "t3a.small"
  key_name             = data.aws_key_pair.social_app_kp.key_name
  ami                  = data.aws_ami.ubuntu.id
  iam_instance_profile = data.aws_iam_instance_profile.read_secretmanager.name

  availability_zone = "us-east-1c"
  subnet_id         = module.vpc.public_subnets[2] # us-east-1c subnet (12.12.3.0/24)

  create_security_group = false
  vpc_security_group_ids = [
    aws_security_group.sg_ssh_and_internet.id,
    aws_security_group.sg_app.id
  ]
  associate_public_ip_address = true

  root_block_device = {
    type                  = "gp3"
    size                  = var.app_server_storage
    delete_on_termination = true
  }

  user_data_base64 = base64encode(templatefile("${path.module}/social-app-app.sh.tpl", {
    monitoring_server_ip = module.ec2_monitoring.private_ip
    db_server_ip         = module.ec2_db.private_ip
    aws_region           = var.aws_region
  }))

  tags = merge(local.common_tags, {
    Name = "social-app-app"
  })
}
*/
