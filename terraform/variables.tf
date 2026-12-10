variable "aws_region" {
  description = "AWS region for all resources"
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Short name used in resource names and tags"
  type        = string
  default     = "bluegreen"
}

variable "vpc_cidr" {
  description = "IP range of the whole VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "One CIDR per public subnet (one per Availability Zone)"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}
