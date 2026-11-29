#!/usr/bin/env bash
# post-deploy.sh — Run after deploying infrastructure
# Verifies resources, outputs, and suggests next actions.
set -euo pipefail

ENV="${ENVIRONMENT:-dev}"

echo ":: post-deploy :: verifying $ENV deployment"

echo ""
echo "  Resources:"
terraform state list 2>/dev/null | head -20 | sed 's/^/    → /'
echo ""

echo "  Outputs:"
terraform output 2>/dev/null | head -10

echo ""
echo ":: post-deploy :: done"
echo ""
echo "  Common next steps:"
echo "    /tf-plan     — review current state vs config"
echo "    git push     — share your changes"