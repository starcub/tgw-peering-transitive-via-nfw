data "aws_availability_zones" "source" {
  provider = aws.source
  state    = "available"
}

data "aws_availability_zones" "inspection" {
  provider = aws.inspection
  state    = "available"
}

data "aws_availability_zones" "destination" {
  provider = aws.destination
  state    = "available"
}

data "aws_caller_identity" "current" {
  provider = aws.source
}

locals {
  common_tags = merge(
    {
      Project   = var.project_name
      ManagedBy = "Terraform"
      Purpose   = "TGW centralized Network Firewall transit test"
    },
    var.tags
  )

  source_az      = data.aws_availability_zones.source.names[0]
  destination_az = data.aws_availability_zones.destination.names[0]

  source_workload_subnet_cidr      = cidrsubnet(var.source_vpc_cidr, 8, 10)
  source_public_subnet_cidr        = cidrsubnet(var.source_vpc_cidr, 8, 20)
  source_tgw_subnet_cidr           = cidrsubnet(var.source_vpc_cidr, 12, 4000)
  destination_workload_subnet_cidr = cidrsubnet(var.destination_vpc_cidr, 8, 10)
  destination_public_subnet_cidr   = cidrsubnet(var.destination_vpc_cidr, 8, 20)
  destination_tgw_subnet_cidr      = cidrsubnet(var.destination_vpc_cidr, 12, 4000)

  source_instance_private_ip      = cidrhost(local.source_workload_subnet_cidr, 10)
  destination_instance_private_ip = cidrhost(local.destination_workload_subnet_cidr, 10)

  inspection_azs = {
    for index, az in slice(data.aws_availability_zones.inspection.names, 0, 2) : az => {
      index                = index
      tgw_subnet_cidr      = cidrsubnet(var.inspection_vpc_cidr, 8, index)
      firewall_subnet_cidr = cidrsubnet(var.inspection_vpc_cidr, 8, index + 10)
    }
  }
}
