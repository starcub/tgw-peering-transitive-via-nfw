# =============================================================================
# Source VPC - eu-west-1
# =============================================================================

resource "aws_vpc" "source" {
  provider             = aws.source
  cidr_block           = var.source_vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.project_name}-source-vpc" }
}

resource "aws_internet_gateway" "source" {
  provider = aws.source
  vpc_id   = aws_vpc.source.id

  tags = { Name = "${var.project_name}-source-igw" }
}

resource "aws_subnet" "source_workload" {
  provider                = aws.source
  vpc_id                  = aws_vpc.source.id
  availability_zone       = local.source_az
  cidr_block              = local.source_workload_subnet_cidr
  map_public_ip_on_launch = false

  tags = { Name = "${var.project_name}-source-workload-private" }
}

resource "aws_subnet" "source_public" {
  provider                = aws.source
  vpc_id                  = aws_vpc.source.id
  availability_zone       = local.source_az
  cidr_block              = local.source_public_subnet_cidr
  map_public_ip_on_launch = false

  tags = { Name = "${var.project_name}-source-nat-public" }
}

resource "aws_subnet" "source_tgw" {
  provider          = aws.source
  vpc_id            = aws_vpc.source.id
  availability_zone = local.source_az
  cidr_block        = local.source_tgw_subnet_cidr

  tags = { Name = "${var.project_name}-source-tgw" }
}

resource "aws_eip" "source_nat" {
  provider = aws.source
  domain   = "vpc"

  tags = { Name = "${var.project_name}-source-nat-eip" }
}

resource "aws_nat_gateway" "source" {
  provider      = aws.source
  allocation_id = aws_eip.source_nat.id
  subnet_id     = aws_subnet.source_public.id

  tags = { Name = "${var.project_name}-source-nat" }

  depends_on = [aws_internet_gateway.source]
}

resource "aws_route_table" "source_public" {
  provider = aws.source
  vpc_id   = aws_vpc.source.id

  tags = { Name = "${var.project_name}-source-public-rt" }
}

resource "aws_route" "source_public_internet" {
  provider               = aws.source
  route_table_id         = aws_route_table.source_public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.source.id
}

resource "aws_route_table_association" "source_public" {
  provider       = aws.source
  subnet_id      = aws_subnet.source_public.id
  route_table_id = aws_route_table.source_public.id
}

resource "aws_route_table" "source_workload" {
  provider = aws.source
  vpc_id   = aws_vpc.source.id

  tags = { Name = "${var.project_name}-source-workload-private-rt" }
}

resource "aws_route" "source_internet" {
  provider               = aws.source
  route_table_id         = aws_route_table.source_workload.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.source.id
}

resource "aws_route" "source_to_destination" {
  provider               = aws.source
  route_table_id         = aws_route_table.source_workload.id
  destination_cidr_block = var.destination_vpc_cidr
  transit_gateway_id     = aws_ec2_transit_gateway.source.id

  depends_on = [aws_ec2_transit_gateway_vpc_attachment.source]
}

resource "aws_route_table_association" "source_workload" {
  provider       = aws.source
  subnet_id      = aws_subnet.source_workload.id
  route_table_id = aws_route_table.source_workload.id
}

resource "aws_route_table" "source_tgw" {
  provider = aws.source
  vpc_id   = aws_vpc.source.id

  tags = { Name = "${var.project_name}-source-tgw-rt" }
}

resource "aws_route_table_association" "source_tgw" {
  provider       = aws.source
  subnet_id      = aws_subnet.source_tgw.id
  route_table_id = aws_route_table.source_tgw.id
}

resource "aws_security_group" "source_test" {
  provider    = aws.source
  name_prefix = "${var.project_name}-source-"
  description = "Allow connectivity tests from the destination VPC"
  vpc_id      = aws_vpc.source.id

  ingress {
    description = "ICMP from destination VPC"
    protocol    = "icmp"
    from_port   = -1
    to_port     = -1
    cidr_blocks = [var.destination_vpc_cidr]
  }

  ingress {
    description = "HTTP test service from destination VPC"
    protocol    = "tcp"
    from_port   = 8080
    to_port     = 8080
    cidr_blocks = [var.destination_vpc_cidr]
  }

  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project_name}-source-test-sg" }

  lifecycle {
    create_before_destroy = true
  }
}

# =============================================================================
# Destination VPC - ap-southeast-1
# =============================================================================

resource "aws_vpc" "destination" {
  provider             = aws.destination
  cidr_block           = var.destination_vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.project_name}-destination-vpc" }
}

resource "aws_internet_gateway" "destination" {
  provider = aws.destination
  vpc_id   = aws_vpc.destination.id

  tags = { Name = "${var.project_name}-destination-igw" }
}

resource "aws_subnet" "destination_workload" {
  provider                = aws.destination
  vpc_id                  = aws_vpc.destination.id
  availability_zone       = local.destination_az
  cidr_block              = local.destination_workload_subnet_cidr
  map_public_ip_on_launch = false

  tags = { Name = "${var.project_name}-destination-workload-private" }
}

resource "aws_subnet" "destination_public" {
  provider                = aws.destination
  vpc_id                  = aws_vpc.destination.id
  availability_zone       = local.destination_az
  cidr_block              = local.destination_public_subnet_cidr
  map_public_ip_on_launch = false

  tags = { Name = "${var.project_name}-destination-nat-public" }
}

resource "aws_subnet" "destination_tgw" {
  provider          = aws.destination
  vpc_id            = aws_vpc.destination.id
  availability_zone = local.destination_az
  cidr_block        = local.destination_tgw_subnet_cidr

  tags = { Name = "${var.project_name}-destination-tgw" }
}

resource "aws_eip" "destination_nat" {
  provider = aws.destination
  domain   = "vpc"

  tags = { Name = "${var.project_name}-destination-nat-eip" }
}

resource "aws_nat_gateway" "destination" {
  provider      = aws.destination
  allocation_id = aws_eip.destination_nat.id
  subnet_id     = aws_subnet.destination_public.id

  tags = { Name = "${var.project_name}-destination-nat" }

  depends_on = [aws_internet_gateway.destination]
}

resource "aws_route_table" "destination_public" {
  provider = aws.destination
  vpc_id   = aws_vpc.destination.id

  tags = { Name = "${var.project_name}-destination-public-rt" }
}

resource "aws_route" "destination_public_internet" {
  provider               = aws.destination
  route_table_id         = aws_route_table.destination_public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.destination.id
}

resource "aws_route_table_association" "destination_public" {
  provider       = aws.destination
  subnet_id      = aws_subnet.destination_public.id
  route_table_id = aws_route_table.destination_public.id
}

resource "aws_route_table" "destination_workload" {
  provider = aws.destination
  vpc_id   = aws_vpc.destination.id

  tags = { Name = "${var.project_name}-destination-workload-private-rt" }
}

resource "aws_route" "destination_internet" {
  provider               = aws.destination
  route_table_id         = aws_route_table.destination_workload.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.destination.id
}

resource "aws_route" "destination_to_source" {
  provider               = aws.destination
  route_table_id         = aws_route_table.destination_workload.id
  destination_cidr_block = var.source_vpc_cidr
  transit_gateway_id     = aws_ec2_transit_gateway.destination.id

  depends_on = [aws_ec2_transit_gateway_vpc_attachment.destination]
}

resource "aws_route_table_association" "destination_workload" {
  provider       = aws.destination
  subnet_id      = aws_subnet.destination_workload.id
  route_table_id = aws_route_table.destination_workload.id
}

resource "aws_route_table" "destination_tgw" {
  provider = aws.destination
  vpc_id   = aws_vpc.destination.id

  tags = { Name = "${var.project_name}-destination-tgw-rt" }
}

resource "aws_route_table_association" "destination_tgw" {
  provider       = aws.destination
  subnet_id      = aws_subnet.destination_tgw.id
  route_table_id = aws_route_table.destination_tgw.id
}

resource "aws_security_group" "destination_test" {
  provider    = aws.destination
  name_prefix = "${var.project_name}-destination-"
  description = "Allow connectivity tests from the source VPC"
  vpc_id      = aws_vpc.destination.id

  ingress {
    description = "ICMP from source VPC"
    protocol    = "icmp"
    from_port   = -1
    to_port     = -1
    cidr_blocks = [var.source_vpc_cidr]
  }

  ingress {
    description = "HTTP test service from source VPC"
    protocol    = "tcp"
    from_port   = 8080
    to_port     = 8080
    cidr_blocks = [var.source_vpc_cidr]
  }

  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project_name}-destination-test-sg" }

  lifecycle {
    create_before_destroy = true
  }
}
