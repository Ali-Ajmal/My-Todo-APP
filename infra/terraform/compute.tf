# Look up the latest official Ubuntu 24.04 image (AMI) instead of hard-coding an ID.
# AMI IDs differ per region and change with every security update.
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical, the company behind Ubuntu

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# Upload the PUBLIC half of your SSH key. AWS puts it on the VM so you (and Ansible)
# can log in with the private half, which never leaves your machine.
resource "aws_key_pair" "deployer" {
  key_name   = "${local.name}-key"
  public_key = file(pathexpand(var.ssh_public_key_path))
}

# The VM.
resource "aws_instance" "app" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.web.id]
  key_name               = aws_key_pair.deployer.key_name

  root_block_device {
    volume_type = "gp3"
    volume_size = var.root_volume_size
    encrypted   = true
  }

  # Require IMDSv2 tokens for the instance metadata service. This blocks a common
  # attack where a vulnerable app is tricked into leaking the VM's AWS credentials.
  metadata_options {
    http_tokens = "required"
  }

  lifecycle {
    # Canonical publishes new Ubuntu images often. Without this, every new image
    # would make Terraform want to DESTROY and recreate the VM. New images are picked
    # up only when the VM is rebuilt on purpose (e.g. destroy + apply).
    ignore_changes = [ami]
  }

  tags = { Name = "${local.name}-app" }
}

# Fixed public IP, only when use_elastic_ip = true (prod).
# count = 1 creates it, count = 0 skips it: the standard "optional resource" pattern.
resource "aws_eip" "app" {
  count    = var.use_elastic_ip ? 1 : 0
  domain   = "vpc"
  instance = aws_instance.app.id

  # The IP can only be attached once the VPC has an internet gateway.
  depends_on = [aws_internet_gateway.main]

  tags = { Name = "${local.name}-eip" }
}
