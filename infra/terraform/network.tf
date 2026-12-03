# The private network the VM lives in.
# Traffic path: Internet <-> Internet Gateway <-> Route table <-> Public subnet <-> VM

# 1. VPC: an isolated network that only this environment uses.
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true # instances get DNS names, which some tools expect

  tags = { Name = "${local.name}-vpc" }
}

# 2. Internet gateway: the VPC's door to the internet. Without it nothing gets in or out.
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${local.name}-igw" }
}

# 3. Public subnet: a slice of the VPC's IP range in one availability zone.
resource "aws_subnet" "public" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.public_subnet_cidr
  availability_zone = data.aws_availability_zones.available.names[0]

  # Instances launched here get a public IP automatically, so they're reachable.
  map_public_ip_on_launch = true

  tags = { Name = "${local.name}-public" }
}

# 4. Route table: "send traffic for any address (0.0.0.0/0) out through the internet gateway".
#    This route is what makes the subnet "public".
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = { Name = "${local.name}-public-rt" }
}

# 5. Attach the route table to the subnet (a table does nothing until it's associated).
resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}
