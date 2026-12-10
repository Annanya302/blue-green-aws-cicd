# Blue goes in the first public subnet (AZ a), Green in the second (AZ b)
locals {
  environments = {
    blue  = 0
    green = 1
  }
}

# Latest Amazon Linux 2023 AMI ID, published by AWS as a public SSM parameter
data "aws_ssm_parameter" "al2023_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_instance" "app" {
  for_each = local.environments

  ami                         = data.aws_ssm_parameter.al2023_ami.value
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public[each.value].id
  vpc_security_group_ids      = [aws_security_group.app.id]
  iam_instance_profile        = aws_iam_instance_profile.ec2_ssm.name
  associate_public_ip_address = true

  # IMDSv2 only: a session token is required to read instance metadata
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = var.root_volume_size_gb
    encrypted   = true
  }

  # Runs once at first boot: install Docker and Git, start Docker
  user_data = <<-EOF
    #!/bin/bash
    set -euxo pipefail
    dnf install -y docker git
    systemctl enable --now docker
  EOF

  user_data_replace_on_change = true

  tags = {
    Name        = "${var.project_name}-${each.key}"
    Environment = each.key
  }

  lifecycle {
    # AWS publishes new AMIs regularly. Without this, a future plan would
    # want to REPLACE the servers just because a newer AMI exists.
    ignore_changes = [ami]
  }
}
