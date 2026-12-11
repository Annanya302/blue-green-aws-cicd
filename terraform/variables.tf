variable "aws_region" {
  description = "AWS region for all resources"
  type        = string
}

variable "project_name" {
  description = "Short name used in resource names and tags"
  type        = string
}

variable "vpc_cidr" {
  description = "IP range of the whole VPC"
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid CIDR block, for example 10.0.0.0/16."
  }
}

variable "public_subnet_cidrs" {
  description = "One CIDR per public subnet (one per Availability Zone)"
  type        = list(string)

  validation {
    condition     = length(var.public_subnet_cidrs) == 2 && alltrue([for c in var.public_subnet_cidrs : can(cidrhost(c, 0))])
    error_message = "Provide exactly 2 valid CIDR blocks (one per Availability Zone)."
  }
}

variable "instance_type" {
  description = "EC2 instance type for the Blue and Green servers"
  type        = string
}

variable "root_volume_size_gb" {
  description = "Size of each instance's root disk in GB"
  type        = number

  validation {
    condition     = var.root_volume_size_gb >= 8 && var.root_volume_size_gb <= 30
    error_message = "root_volume_size_gb must be between 8 and 30."
  }
}

variable "app_port" {
  description = "Port the Docker container is published on"
  type        = number

  validation {
    condition     = var.app_port > 1024 && var.app_port < 65536
    error_message = "app_port must be between 1025 and 65535."
  }
}

variable "health_check_path" {
  description = "URL path the ALB calls to check a server's health"
  type        = string

  validation {
    condition     = startswith(var.health_check_path, "/")
    error_message = "health_check_path must start with /."
  }
}

variable "health_check_interval_seconds" {
  description = "Seconds between ALB health checks"
  type        = number

  validation {
    condition     = var.health_check_interval_seconds >= 5 && var.health_check_interval_seconds <= 300
    error_message = "health_check_interval_seconds must be between 5 and 300."
  }
}

variable "health_check_healthy_threshold" {
  description = "Consecutive successful checks before a target is healthy"
  type        = number

  validation {
    condition     = var.health_check_healthy_threshold >= 2 && var.health_check_healthy_threshold <= 10
    error_message = "health_check_healthy_threshold must be between 2 and 10."
  }
}

variable "deregistration_delay_seconds" {
  description = "Seconds the ALB lets in-flight requests finish when a target is removed"
  type        = number

  validation {
    condition     = var.deregistration_delay_seconds >= 0 && var.deregistration_delay_seconds <= 3600
    error_message = "deregistration_delay_seconds must be between 0 and 3600."
  }
}
