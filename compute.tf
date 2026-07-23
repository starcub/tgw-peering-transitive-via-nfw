# =============================================================================
# Test Instance IAM Role - SSM access without inbound SSH
# =============================================================================

resource "aws_iam_role" "test_instance" {
  provider = aws.source

  name = "${var.project_name}-instance-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })

  tags = { Name = "${var.project_name}-instance-role" }
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  provider = aws.source

  role       = aws_iam_role.test_instance.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "test_instance" {
  provider = aws.source

  name = "${var.project_name}-instance-profile"
  role = aws_iam_role.test_instance.name
}

# Amazon Linux 2023 includes the SSM agent. The private workload subnets use
# NAT Gateways for SSM and package access; traffic between instances uses the
# private TGW path.
data "aws_ami" "source_al2023" {
  provider    = aws.source
  most_recent = true
  owners      = ["137112412989"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_ami" "destination_al2023" {
  provider    = aws.destination
  most_recent = true
  owners      = ["137112412989"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

locals {
  test_service_user_data = <<-USERDATA
    #!/bin/bash
    set -euxo pipefail
    dnf install -y python3
    mkdir -p /opt/connectivity-test
    TOKEN=$(curl -fsS -X PUT -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" http://169.254.169.254/latest/api/token)
    INSTANCE_ID=$(curl -fsS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)
    LOCAL_IP=$(curl -fsS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/local-ipv4)
    cat > /opt/connectivity-test/index.html <<EOF
    Connectivity test server is running.
    Instance: $INSTANCE_ID
    Private IP: $LOCAL_IP
    EOF
    cat > /etc/systemd/system/connectivity-test.service <<'EOF'
    [Unit]
    Description=Connectivity test HTTP server
    After=network-online.target
    Wants=network-online.target

    [Service]
    Type=simple
    ExecStart=/usr/bin/python3 -m http.server 8080 --directory /opt/connectivity-test
    Restart=always

    [Install]
    WantedBy=multi-user.target
    EOF
    systemctl daemon-reload
    systemctl enable --now connectivity-test.service
    systemctl enable --now amazon-ssm-agent
  USERDATA
}

resource "aws_instance" "source" {
  provider = aws.source

  ami                         = data.aws_ami.source_al2023.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.source_workload.id
  private_ip                  = local.source_instance_private_ip
  vpc_security_group_ids      = [aws_security_group.source_test.id]
  associate_public_ip_address = false
  iam_instance_profile        = aws_iam_instance_profile.test_instance.name
  user_data                   = local.test_service_user_data
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 8
    encrypted   = true
  }

  tags = { Name = "${var.project_name}-source-instance" }

  depends_on = [
    aws_iam_role_policy_attachment.ssm_core,
    aws_route.source_internet,
  ]
}

resource "aws_instance" "destination" {
  provider = aws.destination

  ami                         = data.aws_ami.destination_al2023.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.destination_workload.id
  private_ip                  = local.destination_instance_private_ip
  vpc_security_group_ids      = [aws_security_group.destination_test.id]
  associate_public_ip_address = false
  iam_instance_profile        = aws_iam_instance_profile.test_instance.name
  user_data                   = local.test_service_user_data
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 8
    encrypted   = true
  }

  tags = { Name = "${var.project_name}-destination-instance" }

  depends_on = [
    aws_iam_role_policy_attachment.ssm_core,
    aws_route.destination_internet,
  ]
}
