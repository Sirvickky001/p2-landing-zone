module "network" {
  source      = "../../modules/network"
  name_prefix = "p2-dev"
  vpc_cidr    = "10.20.0.0/16"
  az_count    = 2
}

module "security_baseline" {
  source      = "../../modules/security-baseline"
  name_prefix = "p2-dev"
}

#victor