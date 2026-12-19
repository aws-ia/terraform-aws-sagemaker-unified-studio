#####################################################################################
# SageMaker Unified Studio VPC Module
#
# Replicates the VPC that the SMUS console wizard creates via CloudFormation:
#   - VPC with DNS support and DNS hostnames enabled
#   - 1 public subnet (hosts NAT gateway)
#   - 2-4 private subnets across AZs (used by blueprints)
#   - Internet gateway + public route table
#   - NAT gateway + private route table (outbound internet for private subnets)
#   - S3 gateway endpoint on private route table
#   - VPC endpoint security group (HTTPS 443 from VPC CIDR)
#
# All resources are tagged with:
#   CreatedForUseWithSageMakerUnifiedStudio = true
#   for-use-with-amazon-emr-managed-policies = true
#####################################################################################

data "aws_region" "current" {}

data "aws_availability_zones" "available" {
  #checkov:skip=CKV_AWS_394:Example only. Picks the first zones in the region; pass var.availability_zones to pin them
  state = "available"
}

locals {
  region = data.aws_region.current.region

  # Auto-select AZs if not provided
  azs = length(var.availability_zones) > 0 ? var.availability_zones : slice(
    data.aws_availability_zones.available.names,
    0,
    min(var.private_subnet_count, length(data.aws_availability_zones.available.names))
  )

  az_count = length(local.azs)

  # Subnet CIDR calculation: split the VPC into /21 blocks
  # Public subnet gets the first high block, private subnets get the rest
  # Mirrors the wizard: private subnets at .192.0, .200.0, .208.0, .216.0
  # and public at .224.0 (all /21)
  private_subnet_cidrs = [for i in range(local.az_count) : cidrsubnet(var.vpc_cidr, 5, 24 + i)]
  public_subnet_cidr   = cidrsubnet(var.vpc_cidr, 5, 24 + local.az_count)

  common_tags = merge(var.tags, {
    CreatedForUseWithSageMakerUnifiedStudio    = "true"
    "for-use-with-amazon-emr-managed-policies" = "true"
  })
}

#####################################################################################
# VPC
#####################################################################################

resource "aws_vpc" "this" {
  #checkov:skip=CKV2_AWS_11:Example network. Flow logs add a log group, an IAM role and cost; add them for production
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}VPC"
  })
}

#####################################################################################
# Subnets
#####################################################################################

# Private subnets — used by SMUS blueprints (EMR, Redshift, Glue, etc.)
resource "aws_subnet" "private" {
  count = local.az_count

  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.private_subnet_cidrs[count.index]
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = false

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}PrivateSubnet${count.index + 1}"
  })
}

# Public subnet — hosts the NAT gateway
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.public_subnet_cidr
  availability_zone       = local.azs[0]
  map_public_ip_on_launch = false

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}PublicSubnet"
  })
}

#####################################################################################
# Internet Gateway
#####################################################################################

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}IGW"
  })
}

#####################################################################################
# NAT Gateway (public, in the public subnet)
#####################################################################################

resource "aws_eip" "nat" {
  domain = "vpc"

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}NatEIP"
  })
}

resource "aws_nat_gateway" "this" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public.id

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}NatGateway"
  })

  depends_on = [aws_internet_gateway.this]
}

#####################################################################################
# Route Tables
#####################################################################################

# Public route table — IGW for internet access
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  tags = merge(local.common_tags, {
    Name = "PublicRouteTable"
  })
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this.id
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# Private route table — NAT gateway for outbound internet
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}RouteTable"
  })
}

resource "aws_route" "private_nat" {
  route_table_id         = aws_route_table.private.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.this.id
}

resource "aws_route_table_association" "private" {
  count = local.az_count

  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

#####################################################################################
# S3 Gateway Endpoint
#####################################################################################

resource "aws_vpc_endpoint" "s3" {
  vpc_id          = aws_vpc.this.id
  service_name    = "com.amazonaws.${local.region}.s3"
  route_table_ids = [aws_route_table.private.id]

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}S3Endpoint"
  })
}

# Lock down the VPC's default security group: no inbound or outbound rules.
# Nothing in this example uses it; anything that needs traffic gets its own group.
resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}DefaultSG-restricted"
  })
}

#####################################################################################
# VPC Endpoint Security Group
#####################################################################################

resource "aws_security_group" "vpc_endpoint" {
  #checkov:skip=CKV2_AWS_5:Kept to match the console VPC, ready for interface endpoints added later
  name        = "sagemaker-unified-studio-vpc-endpoint"
  description = "Security group for the VPC-endpoints."
  vpc_id      = aws_vpc.this.id

  tags = merge(local.common_tags, {
    Name = "${var.name_prefix}VPCEndpointSG"
  })
}

resource "aws_vpc_security_group_ingress_rule" "vpc_endpoint_https" {
  security_group_id = aws_security_group.vpc_endpoint.id
  description       = "Allows inbound HTTPS access for traffic from VPC"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = var.vpc_cidr
}

resource "aws_vpc_security_group_egress_rule" "vpc_endpoint_https" {
  security_group_id = aws_security_group.vpc_endpoint.id
  description       = "Allows outbound HTTPS access to any IPv4 address"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}
