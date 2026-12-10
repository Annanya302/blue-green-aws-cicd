terraform {
  backend "s3" {
    bucket       = "bluegreen-tfstate-YOUR_ACCOUNT_ID"
    key          = "bluegreen/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}
