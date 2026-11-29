---
name: deploy
description: Deploy infrastructure with Terraform — init, validate, plan, apply, and post-deploy verification.
metadata:
  type: skill
  scope: project
---

# deploy

Standard end-to-end Terraform deployment workflow. Run this from the root of the Terraform project.

## Usage

```bash
/deploy
```

Optionally target a specific environment:

```bash
/deploy environment=staging
```

## Workflow

### 1. Initialize

```bash
terraform init -backend-config="key=$ENV/terraform.tfstate" -upgrade
```

- `-upgrade` upgrades provider plugins to the latest acceptable version.
- Pass a workspace-specific backend key so state is isolated by environment.

### 2. Validate

```bash
terraform validate
```

### 3. Format

```bash
terraform fmt -recursive -check
```

> If `-check` fails, run `terraform fmt -recursive` and commit the formatting changes before continuing.

### 4. Plan

```bash
terraform plan -out=tfplan -var-file="environments/$ENV.tfvars"
```

- Save the plan so the apply is deterministic.
- Review the output before proceeding. If destructive changes are shown, flag them for confirmation.

### 5. Apply

```bash
terraform apply tfplan
```

- Uses the saved plan — no surprises.
- On failure, roll back using the last known-good state version.

### 6. Verify

```bash
terraform state list | head -20
terraform output
```

Quick sanity checks — confirm the expected resources exist and outputs match.

## Safety checks

| Guard | Action |
|---|---|
| No uncommitted changes | `git diff --quiet` or stash first |
| Plan reviewed | Require manual confirmation if `-destroy` or resource replacement appears |
| State locked | Never force-unlock unless the lock holder is confirmed dead |
| Backend reachable | `terraform init` must succeed before planning |

## Environment conventions

| Variable | Default | Description |
|---|---|---|
| `environment` | `dev` | Deployment stage: `dev`, `staging`, `prod` |
| `ENV` | from `environment` | Uppercase alias used in backend key paths |

## Examples

```bash
# Deploy to production with a specific vars file
/deploy environment=prod
# Internally runs: terraform plan -out=tfplan -var-file=environments/prod.tfvars
```

```bash
# Quick dev deploy (uses default `dev`)
/deploy
```