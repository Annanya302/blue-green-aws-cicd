output "vpc_id" {
  description = "ID of the VPC"
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "IDs of the public subnets"
  value       = aws_subnet.public[*].id
}

output "availability_zones_used" {
  description = "AZs of the public subnets"
  value       = aws_subnet.public[*].availability_zone
}

output "blue_instance_id" {
  description = "Instance ID of the Blue server"
  value       = aws_instance.app["blue"].id
}

output "green_instance_id" {
  description = "Instance ID of the Green server"
  value       = aws_instance.app["green"].id
}

output "alb_dns_name" {
  description = "Public DNS name of the load balancer"
  value       = aws_lb.main.dns_name
}

output "listener_arn" {
  description = "ARN of the HTTP listener (the pipeline changes its target)"
  value       = aws_lb_listener.http.arn
}

output "target_group_arns" {
  description = "ARNs of the Blue and Green target groups"
  value       = { for env, tg in aws_lb_target_group.app : env => tg.arn }
}
