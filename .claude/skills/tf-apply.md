---
name: tf-apply
description: Apply a saved terraform plan with safety checks — confirm changes, apply, and verify state.
metadata:
  type: skill
  scope: project
---

# tf-apply

Apply a previously saved `tfplan` file. Running `apply` without a saved plan (plain `terraform apply` without `-out`) is **not** allowed by this skill — the plan must be reviewed first via `tf-plan`.

## Usage

```bash
/tf-apply [plan=] [auto-approve]
```

## Safety gates

Before any apply executes, the following checks must pass:

| Gate | Check |
|---|---|
| Plan exists | `test -f tfplan` — fail if missing |
| Plan reviewed | Confirm the user has seen plan output |
| Working tree clean | `git diff --quiet` — uncommitted changes must be stashed |
| No drift | `terraform validate` passes |
| State unlocked | No `.terraform.tfstate.lock.info` present |

## Workflow

### 1. Verify the plan

```bash
terraform show -no-color tfplan | head -80
```

Show the user enough of the plan to confirm intent.

### 2. Apply

```bash
terraform apply tfplan
```

- Uses the saved plan — no re-planning, no surprises.
- `auto-approve` skips the final confirmation prompt (use only in CI).

### 3. Refresh & capture outputs

```bash
terraform refresh 2>/dev/null
terraform output -json > outputs.json
```

### 4. Commit state changes (if applicable)

If the Terraform project is in the same repo as the state backend is remote, no commit is needed. If using local state:

```bash
git add terraform.tfstate
git commit -m "chore: update terraform state after apply"
```

## Recovery on failure

| Outcome | Action |
|---|---|
| Apply partially failed | Investigate which resources succeeded; re-apply with `terraform apply -target` |
| Lock stuck | `terraform force-unlock <LOCK_ID>` after confirming no other process holds it |
| State corrupted | Restore from the most recent state version in S3 (versioning enabled) |
| Plan out of date | Re-run `tf-plan` — the plan was generated against a stale state |

## Options

| Variable | Default | Description |
|---|---|---|
| `plan` | `tfplan` | Plan file to apply |
| `auto-approve` | `false` | Set to `true` to skip confirmation prompt (CI only) |

## Examples

```bash
# Standard apply with confirmation
/tf-apply
```

```bash
# CI-style unattended apply
/tf-apply auto-approve
```

```bash
# Custom plan file
/tf-apply plan=myplan
```