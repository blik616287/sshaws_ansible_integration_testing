### AMI - Amazon Linux 2023 (SSM agent pre-installed)
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

### IAM role + instance profile for SSM
resource "aws_iam_role" "ssm" {
  name = "${local.environment_name}-ssm-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })

  tags = local.tags
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ssm.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ssm" {
  name = "${local.environment_name}-ssm-profile"
  role = aws_iam_role.ssm.name
  tags = local.tags
}

### SSH key pair
resource "tls_private_key" "ssh" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "ssh" {
  key_name   = "${local.environment_name}-ssh-key"
  public_key = tls_private_key.ssh.public_key_openssh
  tags       = local.tags
}

### EC2 instances
resource "aws_instance" "ssm_only" {
  ami                    = data.aws_ami.amazon_linux.id
  instance_type          = "t3.micro"
  subnet_id              = module.vpc_network.private_subnets[0].id
  vpc_security_group_ids = [module.vpc_network.security_group_vpc.id]
  iam_instance_profile   = aws_iam_instance_profile.ssm.name
  key_name               = aws_key_pair.ssh.key_name

  tags = {
    Name = "ssm-only-host"
  }
}

resource "aws_instance" "ssm_ssh" {
  ami                    = data.aws_ami.amazon_linux.id
  instance_type          = "t3.micro"
  subnet_id              = module.vpc_network.private_subnets[0].id
  vpc_security_group_ids = [module.vpc_network.security_group_vpc.id]
  iam_instance_profile   = aws_iam_instance_profile.ssm.name
  key_name               = aws_key_pair.ssh.key_name

  tags = {
    Name = "ssm-ssh-host"
  }
}

### Outputs
output "ssm_only_host_id" {
  value = aws_instance.ssm_only.id
}

output "ssm_ssh_host_id" {
  value = aws_instance.ssm_ssh.id
}

output "ssh_private_key" {
  value     = tls_private_key.ssh.private_key_pem
  sensitive = true
}
