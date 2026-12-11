# ------------------------------------------------------------------------------
# Auto Scaling Group and ALB
# ------------------------------------------------------------------------------

# Target Group
resource "aws_lb_target_group" "app" {
  name        = "social-app-tg"
  port        = 8000
  protocol    = "HTTP"
  vpc_id      = module.vpc.vpc_id
  target_type = "instance"

  health_check {
    path                = "/health"
    healthy_threshold   = 5
    unhealthy_threshold = 3
    timeout             = 20
    interval            = 30
  }
}

# ALB
resource "aws_lb" "app" {
  name               = "social-app-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.sg_alb.id]
  subnets            = module.vpc.public_subnets

  tags = merge(
    local.common_tags,
    {
      Name = "social-app-alb"
    }
  )
}

# Listener
resource "aws_lb_listener" "app" {
  load_balancer_arn = aws_lb.app.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}

# Launch Template
resource "aws_launch_template" "app" {
  name_prefix   = "social-app-template-"
  image_id      = data.aws_ami.ubuntu.id
  instance_type = var.app_server_type
  key_name      = data.aws_key_pair.social_app_kp.key_name

  iam_instance_profile {
    name = data.aws_iam_instance_profile.read_secretmanager.name
  }

  vpc_security_group_ids = [
    aws_security_group.sg_ssh_and_internet.id,
    aws_security_group.sg_app.id
  ]

  block_device_mappings {
    device_name = "/dev/sda1"
    ebs {
      volume_size = var.app_server_storage
      volume_type = "gp3"
    }
  }

  user_data = base64encode(templatefile("${path.module}/social-app-app.sh.tpl", {
    monitoring_server_ip = module.ec2_monitoring.private_ip
    db_server_ip         = module.ec2_db.private_ip
    aws_region           = var.aws_region
  }))

  tags = merge(
    local.common_tags,
    {
      Name = "social-app-template"
    }
  )
}

# ASG
resource "aws_autoscaling_group" "app" {
  name                      = "social-app-asg"
  vpc_zone_identifier       = module.vpc.public_subnets
  target_group_arns         = [aws_lb_target_group.app.arn]
  health_check_type         = "ELB"
  health_check_grace_period = 500

  desired_capacity = 2
  min_size         = 2
  max_size         = 4

  launch_template {
    id      = aws_launch_template.app.id
    version = "$Latest"
  }

  instance_maintenance_policy {
    min_healthy_percentage = 100
    max_healthy_percentage = 100
  }
}

# ASG Scaling Policy
resource "aws_autoscaling_policy" "cpu" {
  name                      = "social-app-cpu-policy"
  autoscaling_group_name    = aws_autoscaling_group.app.name
  policy_type               = "TargetTrackingScaling"
  estimated_instance_warmup = 400

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 50.0
  }
}
