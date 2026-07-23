# =============================================================================
# Regional Transit Gateways
# =============================================================================

resource "aws_ec2_transit_gateway" "source" {
  provider = aws.source

  description                     = "Source TGW for ${var.project_name}"
  amazon_side_asn                 = 64513
  default_route_table_association = "disable"
  default_route_table_propagation = "disable"
  dns_support                     = "enable"
  vpn_ecmp_support                = "enable"

  tags = { Name = "${var.project_name}-source-tgw" }
}

resource "aws_ec2_transit_gateway" "central" {
  provider = aws.inspection

  description                     = "Central inspection TGW for ${var.project_name}"
  amazon_side_asn                 = 64512
  default_route_table_association = "disable"
  default_route_table_propagation = "disable"
  dns_support                     = "enable"
  vpn_ecmp_support                = "enable"

  tags = { Name = "${var.project_name}-central-tgw" }
}

resource "aws_ec2_transit_gateway" "destination" {
  provider = aws.destination

  description                     = "Destination TGW for ${var.project_name}"
  amazon_side_asn                 = 64514
  default_route_table_association = "disable"
  default_route_table_propagation = "disable"
  dns_support                     = "enable"
  vpn_ecmp_support                = "enable"

  tags = { Name = "${var.project_name}-destination-tgw" }
}

# =============================================================================
# VPC Attachments
# =============================================================================

resource "aws_ec2_transit_gateway_vpc_attachment" "source" {
  provider = aws.source

  transit_gateway_id                              = aws_ec2_transit_gateway.source.id
  vpc_id                                          = aws_vpc.source.id
  subnet_ids                                      = [aws_subnet.source_tgw.id]
  dns_support                                     = "enable"
  ipv6_support                                    = "disable"
  appliance_mode_support                          = "disable"
  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false

  tags = { Name = "${var.project_name}-source-vpc-attachment" }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "inspection" {
  provider = aws.inspection

  transit_gateway_id                              = aws_ec2_transit_gateway.central.id
  vpc_id                                          = aws_vpc.inspection.id
  subnet_ids                                      = [for subnet in aws_subnet.inspection_tgw : subnet.id]
  dns_support                                     = "enable"
  ipv6_support                                    = "disable"
  appliance_mode_support                          = "enable"
  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false

  tags = { Name = "${var.project_name}-inspection-vpc-attachment" }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "destination" {
  provider = aws.destination

  transit_gateway_id                              = aws_ec2_transit_gateway.destination.id
  vpc_id                                          = aws_vpc.destination.id
  subnet_ids                                      = [aws_subnet.destination_tgw.id]
  dns_support                                     = "enable"
  ipv6_support                                    = "disable"
  appliance_mode_support                          = "disable"
  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false

  tags = { Name = "${var.project_name}-destination-vpc-attachment" }
}

# =============================================================================
# Inter-Region TGW Peerings - no direct source/destination peering
# =============================================================================

resource "aws_ec2_transit_gateway_peering_attachment" "central_source" {
  provider = aws.inspection

  transit_gateway_id      = aws_ec2_transit_gateway.central.id
  peer_transit_gateway_id = aws_ec2_transit_gateway.source.id
  peer_region             = var.source_region

  tags = { Name = "${var.project_name}-central-source-peering" }
}

resource "aws_ec2_transit_gateway_peering_attachment_accepter" "central_source" {
  provider = aws.source

  transit_gateway_attachment_id = aws_ec2_transit_gateway_peering_attachment.central_source.id

  tags = { Name = "${var.project_name}-central-source-peering-accepter" }
}

resource "aws_ec2_transit_gateway_peering_attachment" "central_destination" {
  provider = aws.inspection

  transit_gateway_id      = aws_ec2_transit_gateway.central.id
  peer_transit_gateway_id = aws_ec2_transit_gateway.destination.id
  peer_region             = var.destination_region

  tags = { Name = "${var.project_name}-central-destination-peering" }
}

resource "aws_ec2_transit_gateway_peering_attachment_accepter" "central_destination" {
  provider = aws.destination

  transit_gateway_attachment_id = aws_ec2_transit_gateway_peering_attachment.central_destination.id

  tags = { Name = "${var.project_name}-central-destination-peering-accepter" }
}

# =============================================================================
# TGW Route Tables
# =============================================================================

resource "aws_ec2_transit_gateway_route_table" "source_edge" {
  provider           = aws.source
  transit_gateway_id = aws_ec2_transit_gateway.source.id

  tags = { Name = "${var.project_name}-source-edge-rt" }
}

resource "aws_ec2_transit_gateway_route_table" "central_pre_inspection" {
  provider           = aws.inspection
  transit_gateway_id = aws_ec2_transit_gateway.central.id

  tags = { Name = "${var.project_name}-central-pre-inspection-rt" }
}

resource "aws_ec2_transit_gateway_route_table" "central_post_inspection" {
  provider           = aws.inspection
  transit_gateway_id = aws_ec2_transit_gateway.central.id

  tags = { Name = "${var.project_name}-central-post-inspection-rt" }
}

resource "aws_ec2_transit_gateway_route_table" "destination_edge" {
  provider           = aws.destination
  transit_gateway_id = aws_ec2_transit_gateway.destination.id

  tags = { Name = "${var.project_name}-destination-edge-rt" }
}

# Source edge: the workload VPC and central peering share one routing intent.
resource "aws_ec2_transit_gateway_route_table_association" "source_vpc" {
  provider = aws.source

  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.source.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.source_edge.id
}

resource "aws_ec2_transit_gateway_route_table_propagation" "source_vpc" {
  provider = aws.source

  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.source.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.source_edge.id
}

resource "aws_ec2_transit_gateway_route_table_association" "source_peering" {
  provider = aws.source

  transit_gateway_attachment_id  = aws_ec2_transit_gateway_peering_attachment_accepter.central_source.transit_gateway_attachment_id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.source_edge.id
}

resource "aws_ec2_transit_gateway_route" "source_to_destination" {
  provider = aws.source

  destination_cidr_block         = var.destination_vpc_cidr
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_peering_attachment_accepter.central_source.transit_gateway_attachment_id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.source_edge.id
}

# Central: both peerings enter pre-inspection; only the inspection VPC enters post-inspection.
resource "aws_ec2_transit_gateway_route_table_association" "central_source_peering" {
  provider = aws.inspection

  transit_gateway_attachment_id  = aws_ec2_transit_gateway_peering_attachment.central_source.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.central_pre_inspection.id

  depends_on = [aws_ec2_transit_gateway_peering_attachment_accepter.central_source]
}

resource "aws_ec2_transit_gateway_route_table_association" "central_destination_peering" {
  provider = aws.inspection

  transit_gateway_attachment_id  = aws_ec2_transit_gateway_peering_attachment.central_destination.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.central_pre_inspection.id

  depends_on = [aws_ec2_transit_gateway_peering_attachment_accepter.central_destination]
}

resource "aws_ec2_transit_gateway_route_table_association" "central_inspection_vpc" {
  provider = aws.inspection

  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.inspection.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.central_post_inspection.id
}

resource "aws_ec2_transit_gateway_route" "central_pre_to_inspection" {
  provider = aws.inspection

  destination_cidr_block         = "0.0.0.0/0"
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.inspection.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.central_pre_inspection.id
}

resource "aws_ec2_transit_gateway_route" "central_post_to_source" {
  provider = aws.inspection

  destination_cidr_block         = var.source_vpc_cidr
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_peering_attachment.central_source.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.central_post_inspection.id

  depends_on = [aws_ec2_transit_gateway_peering_attachment_accepter.central_source]
}

resource "aws_ec2_transit_gateway_route" "central_post_to_destination" {
  provider = aws.inspection

  destination_cidr_block         = var.destination_vpc_cidr
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_peering_attachment.central_destination.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.central_post_inspection.id

  depends_on = [aws_ec2_transit_gateway_peering_attachment_accepter.central_destination]
}

# Destination edge: the workload VPC and central peering share one routing intent.
resource "aws_ec2_transit_gateway_route_table_association" "destination_vpc" {
  provider = aws.destination

  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.destination.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.destination_edge.id
}

resource "aws_ec2_transit_gateway_route_table_propagation" "destination_vpc" {
  provider = aws.destination

  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.destination.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.destination_edge.id
}

resource "aws_ec2_transit_gateway_route_table_association" "destination_peering" {
  provider = aws.destination

  transit_gateway_attachment_id  = aws_ec2_transit_gateway_peering_attachment_accepter.central_destination.transit_gateway_attachment_id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.destination_edge.id
}

resource "aws_ec2_transit_gateway_route" "destination_to_source" {
  provider = aws.destination

  destination_cidr_block         = var.source_vpc_cidr
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_peering_attachment_accepter.central_destination.transit_gateway_attachment_id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.destination_edge.id
}
