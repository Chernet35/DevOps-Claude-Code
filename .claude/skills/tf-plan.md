---
name: tf-plan
description: Run terraform plan with best-practice flags, save the plan file, and review changes before apply.
metadata:
  type: skill
  scope: project
---

# tf-plan

Generate and review a Terraform execution plan. Always use this before `tf-apply` to catch unintended changes.

## Usage

```bash
/tf-plan [var_file=] [out=] [destroy]
```

## Workflow

### 1. Init (if not already done)

```bash
terraform init -reconfigure 2>/dev/null || terraform init
```

### 2. Select workspace

```bash
terraform workspace select $ENV 2>/dev/null || terraform workspace new $ENV
```

### 3. Validate

```bash
terraform validate
```

### 4. Plan

```bash
terraform plan \
  -out=tfplan \
  -var-file="environments/${ENV}.tfvars" \
  -detailed-exitcode \
  [-destroy]
```

| Flag | Purpose |
|---|---|
| `-out=tfplan` | Saves plan so `apply` is deterministic |
| `-detailed-exitcode` | `2` = changes detected; `0` = no changes |
| `-var-file=...` | Loads environment-specific variables |
| `-destroy` | Plan a full teardown (requires explicit intent) |

### 5. Show summary

```bash
terraform show tfplan
```

## Review checklist

Check the plan output for:

- [ ] Resources being **replaced** — is downtime acceptable?
- [ ] Resources being **destroyed** — is that intentional?
- [ ] Sensitive values in plain text in the plan?
- [ ] New resources that increase cost?
- [ ] IAM policy changes that could widen permissions?

## Options

| Variable | Default | Description |
|---|---|---|
| `var_file` | `environments/$ENV.tfvars` | Path to variable file |
| `out` | `tfplan` | Plan output file name |
| `destroy` | unset | Pass `destroy=1` to plan a teardown |

## Examples

```bash
# Standard plan
/tf-plan
```

```bash
# Plan destruction
/tf-plan destroy
```

```bash
# Custom vars file
/tf-plan var_file=ci.tfvars
```