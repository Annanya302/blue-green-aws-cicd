# Blue-Green CI/CD Pipeline for a Production Web Application on AWS

Academic project demonstrating zero-downtime blue-green deployment on AWS.

## Stack
AWS (VPC, EC2, ALB), Terraform, Docker Engine on EC2, GitHub Actions,
SSM Session Manager / Run Command, IAM + GitHub OIDC, CloudWatch,
Node.js + Express.

## Status
- [x] Phase 1: Foundation and local setup
- [ ] Phase 2: Demo application and Dockerfile

## Security notes
- No AWS access keys are stored in this repository.
- Terraform state and secrets are excluded via .gitignore.