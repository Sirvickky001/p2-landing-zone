# Checkov decisions

Every Checkov finding in this repo was either fixed in code or skipped with a written reason. Skips live inside the resource they apply to, as `#checkov:skip=ID:reason`, so the reason travels with the code. The pipeline runs Checkov with `soft_fail: false`, so any new finding fails the pull request.

Reproduce locally:

```
checkov -d . --framework terraform --compact --quiet
```

## Summary

| Decision | Count |
|---|---|
| Fixed in code | 4 findings in the first round, plus S3 hardening applied to the CloudTrail and Config log buckets |
| Skipped with a written reason | 17 distinct checks, listed below |

## Fixed

| ID | Resource | Finding | What I changed |
|---|---|---|---|
| CKV_AWS_109 | Apply role IAM policy (bootstrap) | Permissions management without constraints | Scoped the resource to `role/p2-dev-*` instead of `*` |
| CKV_AWS_356 | Apply role IAM policy (bootstrap) | `*` as the resource for restrictable actions | Same change: the apply role can only manage roles with my prefix, so it cannot modify itself or its sibling roles |
| CKV2_AWS_61 | State bucket (bootstrap) | No lifecycle configuration | Added a rule that expires old object versions after 90 days and aborts incomplete uploads after 7 |
| Several S3 checks | CloudTrail and Config log buckets | Missing public access block, versioning, encryption, lifecycle | Added all four to both buckets |
| CKV_AWS_135 | Hardened instance | EBS optimization not set | Fixed | Set `ebs_optimized = true`, which is free on T3 instances |

## Skipped: bootstrap

| ID | Resource | What it wants | Reason | In production |
|---|---|---|---|---|
| CKV_AWS_119 | DynamoDB lock table | Customer managed KMS key | The table holds only transient lock records, no secrets, and default encryption at rest applies | Customer managed key |
| CKV_AWS_28 | DynamoDB lock table | Point in time recovery | Lock entries are temporary, and the state itself is protected by S3 versioning | Enable it |
| CKV_AWS_144 | State bucket and both log buckets | Cross region replication | Single region by design for a dev environment, versioning covers recovery | Replicate to a second region |
| CKV_AWS_145 | State bucket and both log buckets | KMS encryption by default | Encrypted with AES256 | Customer managed KMS key |
| CKV2_AWS_62 | State bucket and both log buckets | Event notifications | No consumer for them | Add when something consumes events |
| CKV_AWS_18 | State bucket and both log buckets | Access logging | Needs a second logging bucket, which raises the same findings. CloudTrail covers management activity | Central logging bucket |

## Skipped: network module

| ID | Resource | What it wants | Reason | In production |
|---|---|---|---|---|
| CKV_AWS_158 | Flow log group | KMS encryption | Flow logs hold network metadata, not secrets | Customer managed key |
| CKV_AWS_338 | Flow log group | One year retention | 14 days is a deliberate dev cost choice | 365 days |
| CKV_AWS_394 | Availability zones data source | Pinned zone identity | Takes the first `az_count` zones from AWS's sorted list. A newer check | Pass zone names explicitly |

## Skipped: security baseline module

| ID | Resource | What it wants | Reason | In production |
|---|---|---|---|---|
| CKV_AWS_35 | CloudTrail | KMS customer managed key | Logs are encrypted at rest by S3 default encryption. A customer managed key adds key policy complexity and cost | First hardening step |
| CKV_AWS_252 | CloudTrail | An SNS topic | Nothing consumes notifications yet. Project 5 adds alerting through EventBridge | Add alerting |
| CKV2_AWS_10 | CloudTrail | Integration with CloudWatch Logs | EventBridge receives management events directly, and CloudWatch Logs adds ingestion cost | Add if I need metric filters and alarms |
| CKV2_AWS_3 | GuardDuty detector | Enabled across the organisation and regions | Single account, no AWS Organization, one region in use | Enable every region |
| CKV2_AWS_48 | Config recorder | Record all resources | Scoped to the resource types my rules evaluate, to control cost | Record everything |
| CKV2_AWS_45 | Config recorder status | Record all supported resources | Same reason | Record everything |


## Skipped: Compute module

| ID | Resource | Finding | Decision | Reason or change |
|---|---|---|---|---|
| CKV_AWS_88 | Hardened instance | Instance has a public IP | Skipped | No NAT gateway in dev for cost reasons, so the instance needs a public IP for outbound package installs. The security group has zero inbound rules, so nothing can reach it. Production: private subnet with NAT or endpoints |
| CKV_AWS_126 | Hardened instance | Detailed monitoring not enabled | Skipped | Detailed monitoring is billed per metric, and the default 5 minute monitoring is enough for a short lived dev lab. Production: enable it |
| CKV_AWS_135 | Hardened instance | EBS optimization not set | Fixed | Set `ebs_optimized = true`, which is free on T3 instances |

## The break it demo

A branch that opened SSH (port 22) to `0.0.0.0/0` on the instance's security group was blocked by Checkov. The check ID is CKV_AWS_24, and the evidence is in `docs/evidence/checkov-blocked.png`.

## Review rule

Revisit every skip when this moves beyond a dev environment. The "In production" column is the to do list.