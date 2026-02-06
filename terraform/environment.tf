module "vpc_network" {
  source  = "insightsoftmax.jfrog.io/terraform__isc/vpc-network/isc"
  version = "~> 0.1"

  environment_name = local.environment_name
  base_name        = local.base_name
  vpc_cidr         = "172.20.0.0/16"

  tags = {}

  providers = {
    aws.primary_backup   = aws.primary_backup
    aws.secondary_backup = aws.secondary_backup
  }
}
