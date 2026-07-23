terraform {
  required_version = ">= 1.14.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "6.36.0"
    }
  }
}

provider "aws" {
  alias   = "source"
  region  = var.source_region
  profile = var.aws_profile

  default_tags {
    tags = local.common_tags
  }
}

provider "aws" {
  alias   = "inspection"
  region  = var.inspection_region
  profile = var.aws_profile

  default_tags {
    tags = local.common_tags
  }
}

provider "aws" {
  alias   = "destination"
  region  = var.destination_region
  profile = var.aws_profile

  default_tags {
    tags = local.common_tags
  }
}
