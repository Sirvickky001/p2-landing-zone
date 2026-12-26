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

import {
  to = module.security_baseline.aws_guardduty_detector.main
  id = "eed1595c0697abe5d25464b973d51e77"
}

#victor