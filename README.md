# Blue-Green CI/CD Pipeline for a Static Web App on AWS

Zero-downtime blue-green deployment of a static website on AWS.

## Stack
AWS (VPC, EC2, ALB), Terraform, Docker (official nginx image) on EC2,
GitHub Actions, SSM Run Command, IAM + GitHub OIDC, CloudWatch.

## How it works
- Two identical servers: Blue and Green, each with its own ALB target group.
- The ALB listener points at one target group (the live one).
- A deployment installs a Git tag (v1, v2...) on the idle server,
  checks it, then switches the listener. Rollback = switch back.

## Status
- [x] Network, servers, ALB, target groups, listener
- [ ] GitHub OIDC role
- [ ] GitHub Actions workflow
- [ ] CloudWatch monitoring

## Security notes
- No AWS access keys are stored anywhere. GitHub uses OIDC.
- No SSH. Servers are managed with SSM.
- Terraform state, tfvars and backend.hcl are excluded via .gitignore.