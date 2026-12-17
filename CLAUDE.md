# Project context for Claude

Personal job-search service for Jason. Read `docs/design-doc.md` first: it holds every decision made so far (D1–D31) and the next steps.

Key constraints:
- Pure utility: keep the stack boring and cheap. Budget is $60/month total ($30 LLM cap, ~$15 GCP, ~$15 headroom).
- GCP + Terraform + GitHub Actions (Workload Identity Federation, no service-account keys).
- No scraping LinkedIn/Indeed. The service never submits applications; Jason clicks submit.
- All database access goes through the shared `jobsvc.db` package; no raw SQL elsewhere. If the data gains new consumers, build a data API first (see design doc, Data access).
- Never put secret values in Terraform or the repo; add them to Secret Manager by hand.
- Never put resumes, profile YAMLs or other personal documents in the repo; they live in the private GCS bucket (D19).
- When a decision changes, update `docs/design-doc.md`.
