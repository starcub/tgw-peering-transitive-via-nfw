# =============================================================================
# Centralized Inspection VPC - us-east-1
# =============================================================================

resource "aws_vpc" "inspection" {
  provider             = aws.inspection
  cidr_block           = var.inspection_vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.project_name}-inspection-vpc" }
}

resource "aws_subnet" "inspection_tgw" {
  provider = aws.inspection
  for_each = local.inspection_azs

  vpc_id            = aws_vpc.inspection.id
  availability_zone = each.key
  cidr_block        = each.value.tgw_subnet_cidr

  tags = { Name = "${var.project_name}-inspection-tgw-${each.key}" }
}

resource "aws_subnet" "inspection_firewall" {
  provider = aws.inspection
  for_each = local.inspection_azs

  vpc_id            = aws_vpc.inspection.id
  availability_zone = each.key
  cidr_block        = each.value.firewall_subnet_cidr

  tags = { Name = "${var.project_name}-inspection-firewall-${each.key}" }
}

# =============================================================================
# AWS Network Firewall
# =============================================================================

resource "aws_networkfirewall_rule_group" "allow_test_traffic" {
  provider = aws.inspection

  name     = "${var.project_name}-allow-test"
  type     = "STATEFUL"
  capacity = 100

  rule_group {
    stateful_rule_options {
      rule_order = "STRICT_ORDER"
    }

    rules_source {
      rules_string = <<-RULES
        pass icmp ${var.source_vpc_cidr} any <> ${var.destination_vpc_cidr} any (msg:"Allow bidirectional ICMP connectivity tests"; sid:1000001; rev:1;)
        pass tcp ${var.source_vpc_cidr} any <> ${var.destination_vpc_cidr} 8080 (msg:"Allow bidirectional TCP 8080 connectivity tests"; sid:1000002; rev:1;)
      RULES
    }
  }

  tags = { Name = "${var.project_name}-allow-test" }
}

resource "aws_networkfirewall_firewall_policy" "central" {
  provider = aws.inspection

  name = "${var.project_name}-policy"

  firewall_policy {
    stateless_default_actions          = ["aws:forward_to_sfe"]
    stateless_fragment_default_actions = ["aws:forward_to_sfe"]
    stateful_default_actions           = ["aws:drop_strict"]

    stateful_engine_options {
      rule_order = "STRICT_ORDER"
    }

    stateful_rule_group_reference {
      priority     = 100
      resource_arn = aws_networkfirewall_rule_group.allow_test_traffic.arn
    }
  }

  tags = { Name = "${var.project_name}-policy" }
}

resource "aws_networkfirewall_firewall" "central" {
  provider = aws.inspection

  name                = "${var.project_name}-firewall"
  firewall_policy_arn = aws_networkfirewall_firewall_policy.central.arn
  vpc_id              = aws_vpc.inspection.id

  delete_protection                 = false
  firewall_policy_change_protection = false
  subnet_change_protection          = false

  dynamic "subnet_mapping" {
    for_each = aws_subnet.inspection_firewall
    content {
      subnet_id = subnet_mapping.value.id
    }
  }

  tags = { Name = "${var.project_name}-firewall" }
}

locals {
  firewall_endpoints = {
    for sync_state in tolist(aws_networkfirewall_firewall.central.firewall_status[0].sync_states) :
    sync_state.availability_zone => sync_state.attachment[0].endpoint_id
  }
}

resource "aws_cloudwatch_log_group" "nfw_flow" {
  provider = aws.inspection

  name              = "/aws/network-firewall/${var.project_name}/flow"
  retention_in_days = var.log_retention_days
}

resource "aws_cloudwatch_log_group" "nfw_alert" {
  provider = aws.inspection

  name              = "/aws/network-firewall/${var.project_name}/alert"
  retention_in_days = var.log_retention_days
}

resource "aws_networkfirewall_logging_configuration" "central" {
  provider = aws.inspection

  firewall_arn = aws_networkfirewall_firewall.central.arn

  logging_configuration {
    log_destination_config {
      log_destination = {
        logGroup = aws_cloudwatch_log_group.nfw_flow.name
      }
      log_destination_type = "CloudWatchLogs"
      log_type             = "FLOW"
    }

    log_destination_config {
      log_destination = {
        logGroup = aws_cloudwatch_log_group.nfw_alert.name
      }
      log_destination_type = "CloudWatchLogs"
      log_type             = "ALERT"
    }
  }
}

# =============================================================================
# Inspection VPC Routing
# TGW attachment subnets -> same-AZ NFW endpoint -> firewall subnets -> TGW
# =============================================================================

resource "aws_route_table" "inspection_tgw" {
  provider = aws.inspection
  for_each = local.inspection_azs

  vpc_id = aws_vpc.inspection.id

  tags = { Name = "${var.project_name}-inspection-tgw-rt-${each.key}" }
}

resource "aws_route_table_association" "inspection_tgw" {
  provider = aws.inspection
  for_each = local.inspection_azs

  subnet_id      = aws_subnet.inspection_tgw[each.key].id
  route_table_id = aws_route_table.inspection_tgw[each.key].id
}

resource "aws_route" "inspection_tgw_to_firewall_source" {
  provider = aws.inspection
  for_each = local.inspection_azs

  route_table_id         = aws_route_table.inspection_tgw[each.key].id
  destination_cidr_block = var.source_vpc_cidr
  vpc_endpoint_id        = local.firewall_endpoints[each.key]
}

resource "aws_route" "inspection_tgw_to_firewall_destination" {
  provider = aws.inspection
  for_each = local.inspection_azs

  route_table_id         = aws_route_table.inspection_tgw[each.key].id
  destination_cidr_block = var.destination_vpc_cidr
  vpc_endpoint_id        = local.firewall_endpoints[each.key]
}

resource "aws_route_table" "inspection_firewall" {
  provider = aws.inspection
  for_each = local.inspection_azs

  vpc_id = aws_vpc.inspection.id

  tags = { Name = "${var.project_name}-inspection-firewall-rt-${each.key}" }
}

resource "aws_route_table_association" "inspection_firewall" {
  provider = aws.inspection
  for_each = local.inspection_azs

  subnet_id      = aws_subnet.inspection_firewall[each.key].id
  route_table_id = aws_route_table.inspection_firewall[each.key].id
}

resource "aws_route" "inspection_firewall_to_source" {
  provider = aws.inspection
  for_each = local.inspection_azs

  route_table_id         = aws_route_table.inspection_firewall[each.key].id
  destination_cidr_block = var.source_vpc_cidr
  transit_gateway_id     = aws_ec2_transit_gateway.central.id

  depends_on = [aws_ec2_transit_gateway_vpc_attachment.inspection]
}

resource "aws_route" "inspection_firewall_to_destination" {
  provider = aws.inspection
  for_each = local.inspection_azs

  route_table_id         = aws_route_table.inspection_firewall[each.key].id
  destination_cidr_block = var.destination_vpc_cidr
  transit_gateway_id     = aws_ec2_transit_gateway.central.id

  depends_on = [aws_ec2_transit_gateway_vpc_attachment.inspection]
}
