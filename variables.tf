variable "project_name" {
  description = "Prefix used for resource names and tags."
  type        = string
  default     = "tgw-nfw-transit-test"

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.project_name)) && length(var.project_name) <= 32
    error_message = "project_name must contain only lowercase letters, numbers, and hyphens and be at most 32 characters."
  }
}

variable "aws_profile" {
  description = "Optional shared AWS configuration profile. Leave null to use the normal AWS credential chain."
  type        = string
  default     = null
  nullable    = true
}

variable "source_region" {
  description = "Region containing the source VPC and TGW."
  type        = string
  default     = "eu-west-1"
}

variable "inspection_region" {
  description = "Region containing the central TGW, inspection VPC, and Network Firewall."
  type        = string
  default     = "us-east-1"
}

variable "destination_region" {
  description = "Region containing the destination VPC and TGW."
  type        = string
  default     = "ap-southeast-1"
}

variable "source_vpc_cidr" {
  description = "CIDR for the source VPC."
  type        = string
  default     = "10.1.0.0/16"
}

variable "destination_vpc_cidr" {
  description = "CIDR for the destination VPC."
  type        = string
  default     = "10.2.0.0/16"
}

variable "inspection_vpc_cidr" {
  description = "CIDR for the centralized inspection VPC."
  type        = string
  default     = "10.100.0.0/16"
}

variable "instance_type" {
  description = "EC2 instance type for both connectivity test instances."
  type        = string
  default     = "t3.micro"
}

variable "log_retention_days" {
  description = "CloudWatch retention period for Network Firewall flow and alert logs."
  type        = number
  default     = 7
}

variable "tags" {
  description = "Additional tags to apply to all resources."
  type        = map(string)
  default     = {}
}
