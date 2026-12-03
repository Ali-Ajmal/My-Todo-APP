# The firewall. A security group DENIES everything by default; each rule opens one door.
resource "aws_security_group" "web" {
  name        = "${local.name}-web"
  description = "HTTP/HTTPS from anywhere, SSH from allowed IPs only"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${local.name}-web" }
}

# Inbound: HTTP (80). Needed for the site and for Let's Encrypt certificate checks.
resource "aws_vpc_security_group_ingress_rule" "http" {
  security_group_id = aws_security_group.web.id
  description       = "HTTP"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

# Inbound: HTTPS (443).
resource "aws_vpc_security_group_ingress_rule" "https" {
  security_group_id = aws_security_group.web.id
  description       = "HTTPS"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

# Inbound: SSH (22), ONLY from the listed IPs (least privilege).
# for_each creates one rule per CIDR in the list.
resource "aws_vpc_security_group_ingress_rule" "ssh" {
  for_each = toset(var.ssh_allowed_cidrs)

  security_group_id = aws_security_group.web.id
  description       = "SSH from ${each.value}"
  cidr_ipv4         = each.value
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
}

# Outbound: allow everything, so the VM can install packages and pull Docker images.
resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.web.id
  description       = "All outbound traffic"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1" # -1 = all protocols and ports
}
