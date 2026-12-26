resource "aws_guardduty_detector" "main" {
  #checkov:skip=CKV2_AWS_3:Single account, no AWS Organization, one region in use. Production would enable every regio
  enable = true
}