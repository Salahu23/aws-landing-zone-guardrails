# AWS Governed Landing Zone

At most clients I've worked with, compliance lives in documents. Someone writes a policy, and an auditor checks it once a year. I wanted to see what happens when the environment enforces the rules itself: a risky change gets blocked or flagged automatically, and there's a record of it either way.

I'm building this on my own time in a personal AWS account. It's not production-ready, and the list below is honest about what exists yet.

## What's working

- Terraform state lives in an encrypted, versioned S3 bucket. Native S3 locking stops two applies from running at once.
- Sign-in goes through IAM Identity Center with MFA. There are no IAM users. (I set this up in the console; it isn't in Terraform yet.)
- The OU structure is in Terraform. I also imported the two accounts AWS created at setup and moved them into Security and NonProd.
- Three SCPs enforce approved regions, block member-account root users, and lock S3 Block Public Access on. Each one is tested in a member account.

## Account architecture and segregation of duties

This is a one-person lab, so "who can reach it" describes how I'd run it with real teams.

| OU | What lives there | Who can reach it | Why it's separate |
|---|---|---|---|
| Root (management account) | Organizations, Terraform state, billing | Me, through short-lived `aws login` sessions | It's the most powerful account and SCPs don't apply to it, so I keep it nearly empty and rarely use it |
| Security | Identity Center admin account; log archive and security tooling later | Security admins | People running workloads shouldn't be able to touch identity or delete audit logs |
| Workloads / Prod | Live systems (none yet) | The deploy pipeline, plus break-glass access | Gets the strictest SCPs |
| Workloads / NonProd | The build-and-test account | Engineers | Lets people break things without touching prod |
| Sandbox | Experiments (none yet) | Anyone | Budget and region limits keep experiments from getting expensive |

### Access model

- Identity Center runs from a delegated admin account in the Security OU, so day-to-day access never goes through the management account.
- Each account has its own admin group. You get access by being in that group.
- Console and CLI sign-ins both use short-lived credentials. There are no long-term access keys anywhere.

## Preventive controls

Three service control policies (SCPs) are attached to the Workloads and Sandbox OUs. An SCP can't grant anything. It sets a ceiling on every user and role in an account, admins included.

| Control | What it prevents | Principle |
|---|---|---|
| `deny-unapproved-regions` | Regional services outside us-east-1 and us-east-2 | Data residency |
| `deny-s3-public-access-changes` | Turning off account-level S3 Block Public Access | Data exposure prevention |
| `deny-root-user` | Any action by a member account's root user | Segregation of duties |

### How I tested them

SCPs never apply to the management account, so every test ran in a member account in NonProd.

| Control | Test | Result |
|---|---|---|
| `deny-unapproved-regions` | Listed Bedrock models in us-east-2, then in us-west-2 | Worked in us-east-2. Denied in us-west-2, with the error naming this SCP. |
| `deny-s3-public-access-changes` | Tried to delete the account's Block Public Access setting | Denied, with the error naming this SCP. All four settings stayed on. |
| `deny-root-user` | Tried to sign in as the member account's root user | No root credentials exist to sign in with (see below). This SCP is a second layer if credentials are ever restored. |

### Notes

- Global services like IAM, Organizations, STS, billing and support are exempt from the region rule, because they don't run in one region.
- I turned on account-level Block Public Access with the CLI before attaching the SCP, because Terraform only reaches the management account for now. Cross-account roles in a later session will bring it into code.
- The Security OU doesn't have these SCPs yet. It holds the Identity Center account, so I'm changing it last.

### Existing guardrails at Root

AWS's account setup had already put guardrails in place before I started:

| Guardrail | What it does | Managed by |
|---|---|---|
| `AdvancedModeRegionRestrictionSecurityControlPolicy` | Limits member accounts to us-east-2 for regular workloads, with us-east-1 for global services | AWS account setup |
| `ManagedAccountSecurityControlPolicy` | Stops accounts from leaving the organization or closing themselves, and protects the roles AWS uses to manage them | AWS account setup |
| Centralized root access | Member accounts have no standing root credentials. Root-level fixes happen through short sessions started from the management account. | `RootCredentialsManagement` and `RootSessions` |
| `BudgetsSpendLimitDeny...` (4 policies) | Not attached. AWS Budgets attaches one only when a spend limit is close. | AWS Budgets |

How my SCPs fit with them:

- SCPs stack. An action has to get past every SCP between the Root and the account.
- My first version allowed us-east-1 and us-west-2. Combined with the Root policy, that would have blocked regular workloads in every region.
- I changed my approved regions to us-east-1 and us-east-2 so the two layers agree.
- I left AWS's policies in place until I know what the managed setup relies on.

## What's next

- A log archive account in the Security OU that collects CloudTrail logs workloads can't delete
- Role-based access with permission boundaries
- A GitHub Actions pipeline that signs in with OIDC (no stored keys) and runs a policy check on every pull request
- AWS Config rules, with automatic fixes for some violations
- A table mapping each control to NIST 800-53

## How to deploy

### Prerequisites

- Terraform 1.10 or later
- AWS CLI v2, signed in with short-lived credentials (`aws login` or `aws configure sso`). No long-lived access keys.

### 1. Bootstrap the state bucket (one time)

    cd bootstrap
    terraform init
    terraform apply

This creates an encrypted, versioned S3 bucket with public access blocked. Its own state stays local, because the bucket has to exist before it can store anything.

### 2. Deploy the landing zone

    cd landing-zone
    terraform init
    terraform plan
    terraform apply

State goes to the S3 bucket, with native state locking turned on (`use_lockfile = true`).

### Tear down

    cd landing-zone
    terraform destroy

A full destroy stops on purpose. The two imported accounts have `prevent_destroy`, and an OU can't be deleted while it holds accounts. The state bucket also has `prevent_destroy` and is meant to stay.

## Design notes

- The state bucket lives in the management account for now. That's not ideal: the management account should stay nearly empty, since SCPs don't apply to it. I'll move it once a dedicated account exists.