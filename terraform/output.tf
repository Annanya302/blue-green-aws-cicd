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
