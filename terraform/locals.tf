locals {
  client_name                        = "ssh-sbx-hllsnx"
  phase_name                         = "ssh"
  phase_number                       = "hllsnx"
  base_name                          = "subsonic"
  aws_region                         = "us-east-2"
  location                           = "ue2"
  s3_primary_backup_environment_name = "dev01-uw1"
  arena_name                         = "${local.phase_name}-${local.location}"
  environment_name                   = "${local.phase_name}${local.phase_number}-${local.location}"

  tags = {}

  provider_tags = {
    managed-by  = "terraform"
    environment = local.environment_name
    arena       = local.arena_name
    client_name = local.client_name
  }
}
