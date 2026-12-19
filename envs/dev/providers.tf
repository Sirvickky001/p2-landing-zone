provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = {
      Project     = "p2-landing-zone"
      Environment = "dev"
      ManagedBy   = "terraform"
    }
  }
}