# ---------- Application Load Balancer ----------
resource "aws_lb" "main" {
  name               = "${var.project_name}-alb"
  load_balancer_type = "application"
  internal           = false
  security_groups    = [aws_security_group.alb.id]
  subnets            = aws_subnet.public[*].id

  drop_invalid_header_fields = true
  enable_deletion_protection = false # off so terraform destroy works

  tags = {
    Name = "${var.project_name}-alb"
  }
}

# ---------- One target group per environment (blue, green) ----------
resource "aws_lb_target_group" "app" {
  for_each = local.environments

  name                 = "${var.project_name}-${each.key}-tg"
  port                 = var.app_port
  protocol             = "HTTP"
  vpc_id               = aws_vpc.main.id
  target_type          = "instance"
  deregistration_delay = var.deregistration_delay_seconds

  health_check {
    enabled             = true
    path                = var.health_check_path
    port                = "traffic-port"
    protocol            = "HTTP"
    matcher             = "200"
    interval            = var.health_check_interval_seconds
    timeout             = 5
    healthy_threshold   = var.health_check_healthy_threshold
    unhealthy_threshold = 2
  }

  tags = {
    Name        = "${var.project_name}-${each.key}-tg"
    Environment = each.key
  }
}

# ---------- Put each server in its own target group ----------
resource "aws_lb_target_group_attachment" "app" {
  for_each = local.environments

  target_group_arn = aws_lb_target_group.app[each.key].arn
  target_id        = aws_instance.app[each.key].id
  port             = var.app_port
}

# ---------- Listener: port 80, starts on BLUE ----------
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app["blue"].arn
  }

  # Requirement 17: the pipeline owns this field after creation.
  lifecycle {
    ignore_changes = [default_action]
  }

  tags = {
    Name = "${var.project_name}-http-listener"
  }
}
