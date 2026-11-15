# AWS Governed Landing Zone

At most clients I've worked with, compliance lives in documents. Someone
writes a policy, and an auditor checks it once a year. I wanted to see what
happens when the environment enforces the rules itself: a risky change gets
blocked or flagged automatically, and there's a record of it either way.

I'm building this on my own time in a personal AWS account. It's not
production-ready, and the list below is honest about what exists yet.

## What's working
- Terraform state lives in an encrypted, versioned S3 bucket. Native S3 locking stops two applies from running at once.
- Sign-in goes through IAM Identity Center with MFA. There are no IAM users. (I set this up in the console; it isn't in Terraform yet.)
- The OU structure is in Terraform. I also imported the two accounts AWS created at setup and moved them into Security and NonProd.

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
Identity Center runs from a delegated admin account in the Security OU, so day-to-day access never goes through the management account. Each account has its own admin group, and you get access by being in that group. Console and CLI sign-ins both use short-lived credentials, and there are no long-term access keys anywhere.

## What's next
- A log archive account in the Security OU that collects CloudTrail logs workloads can't delete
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
