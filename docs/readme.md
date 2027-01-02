# p2-landing-zone

A guardrailed AWS landing zone built entirely with Terraform and deployed only through a GitHub Actions pipeline that has no stored AWS keys. It includes a hardened EC2 server that applies my own Linux hardening script at first boot.

**Headline results**

- No AWS access keys anywhere: the pipeline logs in with short lived OIDC tokens
- Every change is scanned by Checkov, planned on a pull request, and applied only after a manual approval
- The apply job refuses any plan that destroys a resource
- A deliberate test that opened SSH to the whole internet was blocked by Checkov
- The hardened server has zero inbound ports, is reached through Session Manager, and enforces IMDSv2

## Architecture

```mermaid
flowchart LR
  dev["Developer"] -->|"pull request"| plan["plan workflow<br/>fmt, Checkov, plan"]
  dev -->|"merge to main"| apply["apply workflow<br/>destroy guard, approval gate"]

  subgraph AWS["AWS account, us-east-1"]
    oidc["OIDC provider"]
    planrole["p2-github-plan<br/>read only"]
    applyrole["p2-github-apply<br/>IAM scoped to p2-dev"]
    state[("S3 state bucket<br/>and DynamoDB lock")]
    ssm["Session Manager"]
    subgraph VPC["VPC 10.20.0.0/16"]
      ec2["Hardened EC2<br/>harden.sh, IMDSv2<br/>no inbound ports"]
      s3ep["S3 gateway endpoint"]
      flow["Flow logs"]
    end
    subgraph SEC["Security services"]
      trail["CloudTrail"]
      config["AWS Config<br/>3 managed rules"]
      gd["GuardDuty"]
    end
  end

  plan -->|"OIDC token"| oidc
  apply -->|"OIDC token"| oidc
  oidc --> planrole
  oidc --> applyrole
  planrole -->|"read"| state
  applyrole -->|"read and write"| state
  applyrole -->|"terraform apply"| VPC
  applyrole --> SEC
  op["Operator"] -->|"Session Manager"| ssm --> ec2
```

## Repository layout

```
bootstrap/                  state bucket, lock table, OIDC provider and roles (applied by hand)
modules/network/            VPC, subnets, routing, endpoint, flow logs
modules/security-baseline/  CloudTrail, AWS Config, GuardDuty
modules/compute-hardened/   hardened EC2 instance
envs/dev/                   the environment: backend, provider, module calls
.github/workflows/          plan and apply pipelines
docs/                       Checkov decisions and evidence
```

## What each part does and why

| Part | What it does | Why |
|---|---|---|
| Bootstrap | Versioned, encrypted state bucket with a lifecycle rule, a DynamoDB lock table, the GitHub OIDC provider, and two roles | State and the pipeline's own permissions live outside the pipeline, so it cannot edit itself |
| Network | VPC across two AZs, public and private subnets, a default security group with no rules, an S3 gateway endpoint, flow logs | A locked down foundation with no NAT gateway cost |
| Pipeline | Format check, Checkov, validate and plan on pull requests, gated apply on merge | Nothing reaches AWS without checks and approval |
| Security baseline | Multi region CloudTrail with log file validation, AWS Config recording only the types my rules need, three managed rules, GuardDuty | The account records and watches itself |
| Hardened compute | Ubuntu 24.04 instance, no inbound rules, IMDSv2, encrypted volume, Session Manager access, runs `harden.sh` at first boot | Connects this project to my Linux hardening work |

## How the pipeline works

1. **Pull request:** format check, Checkov, `terraform validate` and `terraform plan`, using the **plan role** (read only, only usable by pull request runs).
2. **Merge to main:** the apply job pauses for my approval on the `dev` environment, creates a plan, **fails if the plan contains any destroy**, then applies using the **apply role** (only usable by that protected environment).
3. **Trust:** each role trusts one exact token subject, which includes my GitHub owner and repo along with their immutable IDs.
4. **Supply chain hygiene:** actions are pinned to full commit SHAs and Dependabot proposes updates.

## Results

| Check | Result |
|---|---|
| Stored AWS keys | None |
| Hardened instance, Lynis hardening index | 73 (Project 1 reference server: 75) |
| IMDSv2 enforced (unauthenticated metadata request) | HTTP 401 |
| Inbound ports open on the instance | 0 |
| Insecure test: SSH open to 0.0.0.0/0 | Blocked by Checkov |

The Lynis score is lower than Project 1 for reasons I traced: Lynis skips SSH tests when the SSH daemon is stopped, and this image differs from my first test server. I verified each control directly with `sshd -T`, `ufw status`, `auditctl -l` and the AIDE database instead of relying on the number.

## Evidence

| What | File |
|---|---|
| Checkov blocking an open SSH rule | `docs/evidence/checkov-blocked.png` |
| Approval gate waiting on the dev environment | `docs/evidence/approval-gate.png` |
| Destroy guard stopping a plan | `docs/evidence/destroy-guard.png` |
| IMDSv2 returning 401 | `docs/evidence/imdsv2-401.png` |
| Checkov findings and decisions | `docs/checkov-decisions.md` |

## Decisions and trade offs

- **Directory per environment** (`envs/dev`) instead of workspaces, so each environment has its own state and a pull request shows exactly which one it touches.
- **Bootstrap applied by hand.** A pipeline that can edit its own roles could escalate its own permissions.
- **Two roles, not one.** Pull requests get a read only role, only the protected environment can apply.
- **IAM scoped by name.** The apply role can only manage roles and profiles named `p2-dev-*`, so it cannot modify itself.
- **Zero required approvals on pull requests,** because I am the only contributor. On a team I would require a review and add CODEOWNERS.
- **Config records only the resource types my rules evaluate,** to control cost.
- **Public subnet with no inbound rules** instead of a NAT gateway. Production would use a private subnet with NAT or endpoints.
- **Replacements applied by hand,** because the pipeline deliberately refuses destroys.
- **AMI changes ignored after creation** so a newer Ubuntu image does not silently replace a working server.
- **Checkov skips are documented individually** with a reason and a production alternative.

## Bugs I hit

| Problem | Cause | Fix |
|---|---|---|
| Provider "does not exist" yet had just been installed | Two letters swapped in one `source` line | Read the error as a contradiction, retyped it |
| CLI was running as root | Old credentials in use | Created an admin IAM user with MFA, deleted the root key |
| OIDC login rejected | GitHub's token subject now includes immutable owner and repo IDs | Printed the token claims, updated both trust policies |
| Pipeline tried to delete a working IAM role | A refactor doubled the prefix in the role name, forcing replacement | Restored resources, fixed the name, added the destroy guard |
| Plan said "No changes" while resources were missing | The module existed but was never called from the environment | Added the module block |
| Apply failed with malformed policy errors | Terraform does not validate policy text, only AWS does at apply | Fixed action names and ARNs, now read the rendered policy |
| GuardDuty create failed | A detector already existed for the account | Imported it with an import block |
| Approval never paused | Protection rules were never set on the environment | Configured required reviewers |
| Checkov parse error after pinning | The pinned SHA was an old release running Checkov 2.x | Reused the SHA from the last passing run |
| Hardening script stopped silently on the new instance | It reloaded an SSH service that was not running yet | Checked first, added an error trap that logs line and command |
| Instance replaced on every apply | Ubuntu image lookup returned a newer AMI | `ignore_changes` on the AMI |

## Limitations and future improvements

- Single environment (`dev`) and a single region.
- The apply role is broad for non IAM services. I would tighten it using CloudTrail data on what the pipeline actually uses.
- The approval happens before the job's plan is generated. A two job design would let me review the exact plan first.
- Log buckets use S3 managed encryption rather than customer managed KMS keys.
- The plan role can read state, which can contain secrets.
- The GuardDuty detector is imported, so destroying this stack would disable GuardDuty for the whole account.
- Bootstrap state is local, so I keep a safe copy outside the repo.
- Account wide S3 and EBS defaults are not managed here.

## How this connects to the other projects

- **Project 1** ([p1-hardened-baseline](https://github.com/Sirvickky001/p1-hardened-baseline.git)): its `harden.sh` runs as user data on the instance here.
- **Project 3** builds container images on the hardened base image and signs them.
- **Project 5** uses the Config rules and GuardDuty findings from this project for automatic remediation.

## Cost and cleanup

CloudTrail, Config and GuardDuty run continuously. The EC2 instance is created for testing and destroyed afterwards with `terraform destroy -target=module.compute_hardened`.
