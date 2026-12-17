#!/usr/bin/env bash
# One-time GCP bootstrap. Run locally with your own Google account (not CI).
# Creates the project, links billing, sets the GCP budget alert ($15/month:
# the GCP share of the $60 total; Anthropic is billed separately),
# enables the minimum APIs, and creates the Terraform state bucket.
#
# Usage:
#   gcloud auth login
#   PROJECT_ID=jason-jobsvc BILLING_ACCOUNT=XXXXXX-XXXXXX-XXXXXX ./infra/bootstrap.sh
set -euo pipefail

: "${PROJECT_ID:?Set PROJECT_ID (globally unique, e.g. jason-jobsvc)}"
: "${BILLING_ACCOUNT:?Set BILLING_ACCOUNT (gcloud billing accounts list)}"
REGION="${REGION:-us-central1}"
BUDGET_USD="${BUDGET_USD:-15}"
STATE_BUCKET="${PROJECT_ID}-tfstate"

echo "==> Creating project ${PROJECT_ID}"
gcloud projects create "${PROJECT_ID}" --name="Job search service"
gcloud config set project "${PROJECT_ID}"

echo "==> Linking billing account"
gcloud billing projects link "${PROJECT_ID}" --billing-account="${BILLING_ACCOUNT}"

echo "==> Enabling bootstrap APIs"
gcloud services enable \
  cloudresourcemanager.googleapis.com \
  serviceusage.googleapis.com \
  iam.googleapis.com \
  billingbudgets.googleapis.com \
  storage.googleapis.com

echo "==> Creating \$${BUDGET_USD}/month budget with email alerts"
# Note: GCP budgets ALERT, they do not stop spending. The hard caps are the
# Anthropic console spend limit and the app's own LLM spend ledger.
gcloud billing budgets create \
  --billing-account="${BILLING_ACCOUNT}" \
  --display-name="jobsvc monthly" \
  --budget-amount="${BUDGET_USD}USD" \
  --filter-projects="projects/${PROJECT_ID}" \
  --threshold-rule=percent=0.5 \
  --threshold-rule=percent=0.9 \
  --threshold-rule=percent=1.0 \
  --threshold-rule=percent=1.0,basis=forecasted-spend

echo "==> Creating Terraform state bucket gs://${STATE_BUCKET}"
gcloud storage buckets create "gs://${STATE_BUCKET}" \
  --location="${REGION}" \
  --uniform-bucket-level-access \
  --public-access-prevention
gcloud storage buckets update "gs://${STATE_BUCKET}" --versioning

cat <<EOF

Bootstrap complete. Next:
  gcloud auth application-default login
  cd infra/terraform
  cp terraform.tfvars.example terraform.tfvars   # fill in values
  terraform init -backend-config="bucket=${STATE_BUCKET}"
  terraform apply
Then copy the outputs into GitHub repo variables (see README).
EOF
