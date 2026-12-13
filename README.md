# Blue-Green CI/CD Pipeline on AWS using Terraform and GitHub Actions

This project demonstrates how to deploy a static website on AWS using a blue-green deployment strategy.

The main goal was to automate application deployments while keeping the existing version available until the new version is ready. If something goes wrong after switching traffic, the pipeline automatically redirects traffic back to the previous version.

The infrastructure is provisioned using Terraform, and GitHub Actions handles the deployment process. The application runs inside an official `nginx:alpine` Docker container on two EC2 instances.

A few design decisions I followed while building this project:

- No SSH access or EC2 key pairs. Instances are managed through AWS Systems Manager (SSM).
- GitHub Actions connects to AWS using OIDC, so there are no long-lived AWS access keys stored in GitHub.
- Terraform manages the AWS infrastructure.
- GitHub Actions handles application deployment and traffic switching.

---

## 1. How the deployment works

The setup uses two EC2 instances, named Blue and Green. Each instance is registered with a separate Application Load Balancer (ALB) target group.

At any point, only one target group receives production traffic. This is the active or live environment. The other environment stays available for the next deployment.

When a new version is pushed to the `main` branch:

1. GitHub Actions authenticates with AWS using OIDC.
2. The workflow checks the ALB listener to identify which environment is currently serving traffic.
3. It selects the other environment for deployment.
4. Using SSM Run Command, it updates the application on that EC2 instance.
5. The workflow performs a local health check on the updated application.
6. If the check passes, the ALB listener is updated to send traffic to the new environment.
7. The workflow checks the target health and verifies the website through the ALB URL.

If the new version fails the post-deployment checks, the listener is switched back to the previous target group.

The workflow also reports the deployment as failed when a rollback is performed, making rejected deployments visible in GitHub Actions.

The ALB listener is used to determine the active environment instead of maintaining a separate deployment-state variable.

### Deployment flow

```text
Push changes to main (webapp/)
              |
              v
       GitHub Actions
              |
              v
       AWS OIDC Login
              |
              v
   Identify active environment
              |
              v
      Select idle environment
              |
              v
    Deploy using SSM Run Command
              |
              v
       Local health check
              |
         Check passed?
          /       \
        No         Yes
        |           |
        v           v
      Stop     Switch ALB listener
                    |
                    v
             Verify new version
                    |
              Healthy?
              /      \
            No        Yes
            |          |
            v          v
         Rollback    Deployment
         to old side  successful
```



---

## 2. Technologies used

| Area                   | Technology                |
| ---------------------- | ------------------------- |
| Cloud platform         | AWS                       |
| Infrastructure as Code | Terraform                 |
| Compute                | Amazon EC2                |
| Load balancing         | Application Load Balancer |
| Containerization       | Docker                    |
| Web server             | Nginx Alpine              |
| CI/CD                  | GitHub Actions            |
| Instance management    | AWS Systems Manager       |
| Authentication         | GitHub OIDC and IAM       |
| Remote state           | Amazon S3                 |

I intentionally kept the deployment setup relatively simple. Services such as ECS, EKS, ECR, CodeDeploy, Jenkins and CodePipeline are not part of this implementation.

---

## 3. Project structure

```text
.
├── .github/
│   └── workflows/
│       └── deploy.yml
│
├── webapp/
│   └── index.html
│
├── terraform/
│   ├── versions.tf
│   ├── backend.tf
│   ├── provider.tf
│   ├── variables.tf
│   ├── network.tf
│   ├── security.tf
│   ├── iam.tf
│   ├── compute.tf
│   ├── alb.tf
│   ├── output.tf
│   └── terraform.tfvars.example
│
├── docs/
│   ├── architecture.png
│   ├── architecture.drawio
│   └── deployment-flow.png
│
└── README.md
```

The Terraform files are separated by responsibility, so networking, security, IAM, compute and load balancing can be managed independently.

The following files are kept locally and are not pushed to GitHub:

- `terraform.tfvars`
- `backend.hcl`
- `.terraform/`
- Terraform state files

---

## 4. Infrastructure and deployment responsibilities

I separated infrastructure management from application deployment to avoid having Terraform interfere with the deployment process.

| Component                 | Responsibility                                    |
| ------------------------- | ------------------------------------------------- |
| Terraform                 | Creates and manages AWS infrastructure            |
| S3                        | Stores Terraform remote state                     |
| GitHub Actions            | Runs the deployment workflow                      |
| AWS Systems Manager       | Executes commands on EC2 instances                |
| Application Load Balancer | Controls which environment receives traffic       |
| IAM and OIDC              | Provides secure access from GitHub Actions to AWS |

One important configuration is:

```hcl
lifecycle {
  ignore_changes = [default_action]
}
```

This is configured for the ALB listener because GitHub Actions changes its default action during deployment.

Without this setting, a later `terraform apply` could revert the listener to the target group defined in the Terraform configuration.

Terraform therefore manages the listener's infrastructure, while the pipeline manages its active forwarding target.

---

## 5. Prerequisites

Before starting, make sure you have:

- An AWS account and an IAM user for local development.
- AWS CLI v2 configured on your machine.
- Terraform 1.10 or later.
- Git installed.
- Windows PowerShell.
- A public GitHub repository.
- AWS region set to `ap-south-1`.

The repository is public because the EC2 instances clone the application source code directly from GitHub without requiring repository credentials.

---

## 6. Setting up the project

### Step 1: Create an S3 bucket for Terraform state

The S3 bucket is created separately because it must exist before Terraform can initialize its remote backend.

Run these commands in PowerShell:

```powershell
$ACCOUNT_ID = aws sts get-caller-identity --query Account --output text
$BUCKET = "bluegreen-tfstate-$ACCOUNT_ID"

aws s3api create-bucket `
  --bucket $BUCKET `
  --region ap-south-1 `
  --create-bucket-configuration LocationConstraint=ap-south-1

aws s3api put-bucket-versioning `
  --bucket $BUCKET `
  --versioning-configuration Status=Enabled

aws s3api put-public-access-block `
  --bucket $BUCKET `
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
```

The bucket has versioning enabled and public access blocked.

### Step 2: Configure Terraform

Navigate to the Terraform directory:

```powershell
cd terraform
```

Copy `terraform.tfvars.example` to `terraform.tfvars` and provide the required values.

Create the backend configuration:

```powershell
@"
bucket       = "bluegreen-tfstate-$ACCOUNT_ID"
key          = "bluegreen/terraform.tfstate"
region       = "ap-south-1"
encrypt      = true
use_lockfile = true
"@ | Set-Content -Path backend.hcl -Encoding ascii
```

### Step 3: Initialize and deploy infrastructure

Run the following commands:

```powershell
terraform fmt
terraform init "-backend-config=backend.hcl"
terraform validate
terraform plan
terraform apply
```

Review the plan before approving the apply operation.

Terraform provisions the VPC, subnets, security groups, IAM resources, EC2 instances, ALB, target groups and listener.

The expected configuration creates approximately 24 resources. The actual count can vary with provider behaviour and configuration changes.

After deployment, allow a few minutes for the EC2 instances to finish initialization and register with Systems Manager.

### Step 4: Configure GitHub OIDC

Create an IAM identity provider in AWS:

- Provider URL: `https://token.actions.githubusercontent.com`
- Audience: `sts.amazonaws.com`

Next, create an IAM role named:

`blue-green-github-deploy-role`

Configure its trust policy and permissions using the policies described in the next section.

### Step 5: Add the GitHub repository variable

In your GitHub repository, navigate to:

Settings → Secrets and variables → Actions → Variables

Create the following variable:

| Name           | Value                                 |
| -------------- | ------------------------------------- |
| `AWS_ROLE_ARN` | ARN of the GitHub deployment IAM role |

The role ARN is stored as a variable because it is not a secret.

### Step 6: Run the first deployment

Open the Actions tab in your GitHub repository.

Select the **Blue-Green Deploy** workflow and run it manually.

You can also trigger it by pushing changes to the `webapp/` directory on the `main` branch.

---

## 7. IAM configuration

GitHub Actions needs permission to communicate with AWS, deploy the application through SSM and update the ALB listener.

I used an IAM role with OIDC authentication instead of storing AWS access keys in GitHub.

### Trust policy

This policy controls which GitHub repository and branch can assume the IAM role.

Replace the placeholders with your actual AWS account ID and GitHub repository identity.

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "GitHubActionsOIDCTrust",
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::<ACCOUNT_ID>:oidc-provider/token.actions.githubusercontent.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
          "token.actions.githubusercontent.com:sub": "repo:<OWNER>@<OWNER_ID>/<REPO>@<REPO_ID>:ref:refs/heads/main"
        }
      }
    }
  ]
}
```

The exact `sub` condition depends on the subject format issued by GitHub. If role assumption fails, check the actual token subject and configure the trust policy accordingly.

### Permission policy

The deployment role needs permission to:

- Send SSM commands to the two EC2 instances.
- Read SSM command results.
- Modify the ALB listener.
- Read the required EC2 and ELB information.

The policy should be restricted to the relevant instance IDs and listener ARN wherever supported.

Use the permission policy below, replacing all placeholders:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "SendCommandToOurInstances",
      "Effect": "Allow",
      "Action": "ssm:SendCommand",
      "Resource": [
        "arn:aws:ec2:ap-south-1:<ACCOUNT_ID>:instance/<BLUE_INSTANCE_ID>",
        "arn:aws:ec2:ap-south-1:<ACCOUNT_ID>:instance/<GREEN_INSTANCE_ID>"
      ]
    },
    {
      "Sid": "UseShellDocument",
      "Effect": "Allow",
      "Action": "ssm:SendCommand",
      "Resource": "arn:aws:ssm:ap-south-1::document/AWS-RunShellScript"
    },
    {
      "Sid": "ReadCommandResults",
      "Effect": "Allow",
      "Action": [
        "ssm:GetCommandInvocation",
        "ssm:ListCommandInvocations"
      ],
      "Resource": "*"
    },
    {
      "Sid": "SwitchOurListener",
      "Effect": "Allow",
      "Action": "elasticloadbalancing:ModifyListener",
      "Resource": "<LISTENER_ARN>"
    },
    {
      "Sid": "ReadOnlyLookups",
      "Effect": "Allow",
      "Action": [
        "elasticloadbalancing:DescribeListeners",
        "elasticloadbalancing:DescribeTargetGroups",
        "elasticloadbalancing:DescribeTargetHealth",
        "elasticloadbalancing:DescribeLoadBalancers",
        "ec2:DescribeInstances"
      ],
      "Resource": "*"
    }
  ]
}
```

**Important:** If you destroy and recreate the infrastructure, the EC2 instance IDs and listener ARN will change. Update the IAM permission policy with the new values before running the deployment workflow again.

---

## 8. Deploying a new application version

The deployment workflow is triggered when changes are pushed to `webapp/` on the `main` branch.

For example, update the version text in `webapp/index.html`:

```html
<h1>Blue-Green Deployment</h1>
<p>Version v2</p>
```

Commit and push the changes:

```powershell
git add webapp
git commit -m "Update application to v2"
git push origin main
```

GitHub Actions will start the deployment workflow automatically.

### Health checks after switching traffic

After the ALB listener is updated, the workflow checks the new environment.

| Check                | What it verifies                                |
| -------------------- | ----------------------------------------------- |
| Target health        | The new target is healthy according to the ALB  |
| HTTP status          | The website responds with HTTP 200              |
| Version verification | The response contains the expected version text |

The checks run every five seconds, for up to 30 attempts.

### When does rollback happen?

The pipeline switches traffic back to the previous target group if:

- The new target becomes unhealthy.
- The HTTP request fails to return status 200 for three consecutive checks.
- The expected version text is missing.
- The new environment does not become healthy within the configured verification period.

The rollback process restores the previous listener configuration and verifies the old environment.

The workflow then finishes with a failed status so that the deployment failure is visible in GitHub Actions.

If deployment or the local health check fails before traffic is switched, the workflow stops without changing the live environment.

---

## 9. Testing automatic rollback

I included a rollback test to check whether the pipeline can recover when the newly deployed application becomes unhealthy.

The test can be performed without modifying the GitHub Actions workflow.

1. Start a new deployment.
2. Wait until the workflow log displays `Traffic switched to <idle>.`
3. Use SSM Run Command to replace the container on the newly active EC2 instance with a test container that returns HTTP 500.
4. Allow the pipeline to perform its verification checks.
5. Check the workflow logs for the rollback operation.
6. Open the ALB URL and verify that the previous application version is serving traffic again.

This tests the rollback mechanism using an actual failure rather than simply forcing the workflow to execute a rollback command.

---

## 10. Manual rollback

If an issue is discovered after the workflow has already completed, traffic can also be switched manually.

Navigate to the Terraform directory:

```powershell
cd terraform
```

Retrieve the target group ARNs and listener ARN:

```powershell
$TGS = terraform output -json target_group_arns | ConvertFrom-Json
$LISTENER = terraform output -raw listener_arn
```

To direct traffic to Blue:

```powershell
aws elbv2 modify-listener `
  --listener-arn $LISTENER `
  --default-actions "Type=forward,TargetGroupArn=$($TGS.blue)"
```

To direct traffic to Green, replace `$TGS.blue` with `$TGS.green`.

---

## 11. Security considerations

Security was considered while setting up both the infrastructure and deployment process.

The main configurations include:

- No SSH access or EC2 key pairs.
- EC2 instances are managed through AWS Systems Manager.
- GitHub Actions uses OIDC to obtain temporary AWS credentials.
- The IAM deployment role is restricted to the required instances and ALB listener.
- EC2 instances require IMDSv2.
- EBS volumes use encryption.
- Application instances accept traffic on port 3000 only from the ALB security group.
- The S3 Terraform state bucket has public access blocked and versioning enabled.
- Terraform variables, backend configuration and state files are excluded from Git.

The GitHub deployment role is restricted to the configured repository and `main` branch through its trust policy.

---

## 12. Estimated AWS cost

The infrastructure uses resources that incur charges while running. The approximate cost depends on AWS pricing, usage and the selected region.

| Resource                     | Billing                                                                  |
| ---------------------------- | ------------------------------------------------------------------------ |
| 2 × EC2 t3.micro             | Hourly instance charges                                                  |
| Application Load Balancer    | Hourly and usage-based charges                                           |
| Public IPv4 addresses        | Hourly charges                                                           |
| S3 state bucket              | Storage and request charges                                              |
| VPC, security groups and IAM | No additional service charge                                             |
| Systems Manager              | Basic features used here are generally available at no additional charge |

The original estimate for this setup is around ₹6–7 per hour, but actual costs should be checked using the AWS Pricing Calculator, especially for public IPv4 addresses and load balancing.

**Remember to destroy the infrastructure when you are finished testing.**

```powershell
cd terraform

terraform plan -destroy
terraform destroy
```

The S3 state bucket was created separately, so it remains after Terraform destroys the infrastructure. Delete it separately only when you no longer need the state or its history.

---

## 13. Current limitations and possible improvements

This project focuses on demonstrating blue-green deployment and rollback without introducing too many AWS services.

There are a few things that could be improved in a production implementation:

- **Application:** The website is a static Nginx application. A production setup could use versioned custom Docker images.
- **Container registry:** Docker Hub is used instead of a private registry such as ECR.
- **HTTPS:** The current ALB configuration uses HTTP. HTTPS could be added using ACM and a domain name.
- **Network architecture:** EC2 instances currently run in public subnets. A production design would normally use private subnets with suitable NAT or VPC endpoints.
- **High availability:** Each environment has one EC2 instance. Auto Scaling groups could improve availability.
- **Pre-deployment validation:** The new target group is not independently verified through the production listener before traffic is switched. A separate test listener could be used to validate it first.
- **Monitoring:** CloudWatch dashboards and alarms have not been implemented yet.
- **IAM management:** The GitHub OIDC provider and deployment role are currently created manually. They could also be managed through Terraform.
- **SSM restrictions:** The deployment role can execute shell commands on the two configured instances using `AWS-RunShellScript`. A restricted custom SSM document would provide tighter control.

These are areas for further development rather than features currently included in the project.

---

## 14. Troubleshooting

| Problem                                                   | Possible reason / solution                                                     |
| --------------------------------------------------------- | ------------------------------------------------------------------------------ |
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | Check the GitHub OIDC trust policy, repository subject and `AWS_ROLE_ARN`.     |
| Rollback happens even though the website opens            | Check the ALB target group health check path. It should be `/`.                |
| `docker: command not found` through SSM                   | EC2 user data may still be installing Docker. Wait a few minutes and retry.    |
| `terraform init` positional argument error                | Use `terraform init "-backend-config=backend.hcl"` in PowerShell.              |
| Character encoding error while printing logs              | This can be a Windows console encoding issue rather than an application error. |
| `SendCommand` returns AccessDenied                        | Check the EC2 instance IDs in the IAM policy.                                  |
| `ModifyListener` returns AccessDenied                     | Verify that the listener ARN in the IAM policy is still correct.               |

---

## 15. What this project demonstrates

Through this project, I worked with several AWS and DevOps concepts together:

- Infrastructure provisioning using Terraform.
- Blue-green deployment and traffic management using an ALB.
- Docker-based application deployment on EC2.
- Remote server management using AWS Systems Manager.
- GitHub Actions workflows for automated deployments.
- GitHub OIDC integration with AWS IAM.
- IAM permissions and least-privilege access.
- Deployment health checks and automatic rollback.
- Terraform remote state management using S3.

The project helped me understand how infrastructure provisioning, application deployment, traffic switching and failure recovery fit together in a CI/CD workflow.

