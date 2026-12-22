#s3-backend-bucket-main
terraform {
  backend "s3" {
    bucket         = "p2lock-bucket"
    key            = "envs/dev/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "p2-landing-zone-tflock"
    encrypt        = true
  }
}
