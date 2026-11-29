#!/usr/bin/env bash
# pre-commit.sh — Run before `git commit`
# Checks: terraform fmt, no secrets, no .tfstate in repo.
set -euo pipefail

echo ":: pre-commit :: checking terraform formatting"
if command -v terraform &>/dev/null; then
  if ! terraform fmt -recursive -check 2>/dev/null; then
    echo "  ⚠  Terraform files not formatted. Run: terraform fmt -recursive"
    exit 1
  fi
fi

echo ":: pre-commit :: scanning for secrets in staged files"
STAGED=$(git diff --cached --name-only)
if echo "$STAGED" | grep -qiE '\.(env|aws-credentials|pem|key)$'; then
  echo "  ✗  Staged files appear to contain secrets (.env, .key, .pem). Review before committing."
  exit 1
fi

echo ":: pre-commit :: checking for terraform state in commit"
if echo "$STAGED" | grep -qE 'terraform\.tfstate'; then
  echo "  ⚠  Local terraform state is staged. Use remote state backends (S3) instead."
  exit 1
fi

echo ":: pre-commit :: OK"
