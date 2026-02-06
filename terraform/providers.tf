terraform {
  required_version = ">= 1.9.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 4.16"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }
  cloud {
    organization = "cfd-on-armada"
    workspaces {
      name = "ssh-sbx-hllsnx"
    }
  }
}

provider "aws" {
  region = "us-east-2"
  default_tags {
    tags = merge(local.provider_tags, local.tags, { region = "us-east-2" })
  }
}

provider "aws" {
  alias  = "primary_backup"
  region = "us-east-1"
  default_tags {
    tags = merge(local.provider_tags, local.tags, { region = "us-east-1" })
  }
}

provider "aws" {
  alias  = "secondary_backup"
  region = "eu-north-1"
  default_tags {
    tags = merge(local.provider_tags, local.tags, { region = "eu-north-1" })
  }
}
