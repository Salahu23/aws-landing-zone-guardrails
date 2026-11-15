# AWS Governed Landing Zone

At most clients I've worked with, compliance lives in documents. Someone
writes a policy, and an auditor checks it once a year. I wanted to see what
happens when the environment enforces the rules itself: a risky change gets
blocked or flagged automatically, and there's a record of it either way.

I'm building this on my own time in a personal AWS account. It's not
production-ready, and the list below is honest about what exists yet.

## What's working
- Terraform state lives in an encrypted, versioned S3 bucket, with native S3
  locking so two applies can't run at once.
- Sign-in goes through single sign-on with MFA required, and there are no IAM
  users. (I set this up in the console; it isn't in Terraform yet.)
- The organization's account structure (Security, Workloads/Prod/NonProd, Sandbox) and account placement are managed in Terraform.

## Account architecture and segregation of duties

| OU | What lives there | Who can reach it | Why it's separate |
|---|---|---|---|
| Root (management account) | AWS Organizations, Terraform state, billing | Me only, through short-lived `aws login` sessions | Most powerful account. SCPs don't apply to it, so it's kept nearly empty and used rarely |
| Security | Identity Center admin account; log archive and security tooling (planned) | Security admins | Keeps identity and audit evidence away from the people running workloads |
| Workloads / Prod | Live systems (planned) | The deployment pipeline, plus break-glass access | Strictest guardrails |
| Workloads / NonProd | Build-and-test account | Engineers | Teams can test freely without touching production |
| Sandbox | Experiments (planned) | Anyone, within tight limits | Freedom to try things, contained by budget and region rules |

**Access model.** IAM Identity Center is administered from a delegated admin account in the Security OU, not the management account. Access to each account is granted by group membership, one admin group per account. Every sign-in, console or CLI, uses short-lived credentials. There are no IAM users and no long-term access keys.

## What's next
- Separate accounts for security, logging, workloads, and a sandbox
- Service Control Policies that lock down root, restrict regions, and block
  public S3 buckets
- Role-based access with permission boundaries
- A GitHub Actions pipeline that signs in with OIDC (no stored keys) and runs
  a policy check on every pull request
- AWS Config rules, with automatic fixes for some violations
- A table mapping each control to NIST 800-53

## How to deploy

### Prerequisites
- Terraform 1.10 or later
- AWS CLI v2, signed in with short-lived credentials (`aws login` or
  `aws configure sso`). No long-lived access keys.

### 1. Bootstrap the state bucket (one time)
```
cd bootstrap
terraform init
terraform apply
```
This creates an encrypted, versioned S3 bucket with public access blocked.
Its own state stays local, because the bucket has to exist before it can
store anything.

### 2. Deploy the landing zone
```
cd landing-zone
terraform init
terraform plan
terraform apply
```
State goes to the S3 bucket, with native state locking turned on
(`use_lockfile = true`).

### Tear down
```
cd landing-zone
terraform destroy
```
The state bucket has `prevent_destroy` set and is meant to stay.

### Design notes
- The state bucket lives in the management account for now. That's not
  ideal: the management account should stay nearly empty, since Service
  Control Policies don't apply to it. I'll move it once a dedicated account
  exists. in the management account. Best practice is to keep the management account nearly empty, since Service Control Policies don't apply to it. This will move once a dedicated account exists.
