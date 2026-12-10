provider "aws" {
  region = var.aws_region

  # Every resource gets these tags automatically (useful for cost tracking)
  default_tags {
    tags = {
      Project   = var.project_name
      ManagedBy = "terraform"
    }
  }
}
