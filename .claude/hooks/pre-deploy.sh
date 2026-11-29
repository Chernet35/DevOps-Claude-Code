#!/usr/bin/env bash
# pre-deploy.sh — Validate environment before deployment
set -euo pipefail

ENV="${ENVIRONMENT:-dev}"
echo ":: pre-deploy :: validating $ENV"

# Check vars file exists
if [[ ! -f "environments/${ENV}.tfvars" ]]; then
  echo "  ✗  Missing environments/${ENV}.tfvars"
  exit 1
fi

# Confirm production deploys
if [[ "$ENV" == "prod" ]]; then
  echo "  ◆  PRODUCTION — type 'yes' to confirm:"
  read -r CONFIRM
  if [[ "$CONFIRM" != "yes" ]]; then
    echo "  ✗  Aborted"
    exit 1
  fi
fi

echo ":: pre-deploy :: OK ($ENV)"