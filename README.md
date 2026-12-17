# job-matching-applying-service

Personal service that finds, ranks, and helps apply to roles. Design doc: [docs/design-doc.md](docs/design-doc.md).

## Budget: $60/month

| Bucket | Cap | How it's enforced |
|---|---|---|
| LLM (Anthropic API) | $30 | Anthropic Console monthly spend limit (hard stop) + app-level spend ledger that skips LLM steps once the month's cap is hit |
| GCP infra | ~$15 | Cloud SQL db-f1-micro is the main fixed cost; everything else is near free tier |
| Headroom | ~$15 | Paid aggregators only if there's room later |

The GCP budget only sees GCP spend (Anthropic bills separately), so it is set to the GCP bucket, $15. Its alerts fire at 50%, 90%, 100% actual and 100% forecasted. They **alert only**; they don't stop spending.

## GCP setup (one time)

1. **Prereqs:** a Google account with a billing account, the `gcloud` CLI, and Terraform ≥ 1.6.
2. **Bootstrap** (creates project, links billing, budget, state bucket):
   ```bash
   gcloud auth login
   gcloud billing accounts list            # copy the ACCOUNT_ID
   PROJECT_ID=jason-jobsvc BILLING_ACCOUNT=XXXXXX-XXXXXX-XXXXXX ./infra/bootstrap.sh
   ```
3. **First Terraform apply, run locally.** CI can't log in until this creates Workload Identity Federation.
   ```bash
   gcloud auth application-default login
   cd infra/terraform
   cp terraform.tfvars.example terraform.tfvars   # edit values
   terraform init -backend-config="bucket=${PROJECT_ID}-tfstate"
   terraform apply
   ```
4. **GitHub repo variables** (Settings → Secrets and variables → Actions → Variables):
   - `GCP_PROJECT_ID`, `GCP_REGION`
   - `WIF_PROVIDER` = `terraform output -raw wif_provider`
   - `DEPLOYER_SA` = `terraform output -raw deployer_sa`
5. **Add the Anthropic key** and set a **$30 monthly spend limit** in the Anthropic Console:
   ```bash
   printf '%s' "$ANTHROPIC_API_KEY" | gcloud secrets versions add anthropic-api-key --data-file=-
   ```
6. **pgvector** is enabled by the first Alembic migration (run by the `migrate` Cloud Run job; the database has no public IP, so it can't be reached from a laptop).

From then on, PRs touching `infra/terraform` get a plan, and merges to `main` apply.

## Layout
Everything lives at the repo root (it was previously nested under `job-search-service/`).
```
docs/
  design-doc.md           decisions and architecture (source of truth)
  build-order.md          broad build stages and what each needs
infra/
  bootstrap.sh            one-time project + billing + budget + state bucket
  terraform/              APIs, WIF, service accounts, Artifact Registry, Cloud SQL, secrets
.github/workflows/
  terraform.yml           plan on PR, apply on main
```

## Not yet built
Cloud Run jobs and Scheduler triggers are added once the first container image (the ingest job) exists.
