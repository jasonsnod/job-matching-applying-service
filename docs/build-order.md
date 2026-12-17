# Build Order

_Last updated: 2026-12-17. The broad order for building the service. What each piece does and why is in [design-doc.md](design-doc.md); D-numbers refer to its decisions table._

**Approach:** get a small version working end to end first (a short list of companies, through to a real digest email), then widen it to the full company universe. Problems with matching or ranking are cheaper to find with 50 companies than with 10,000.

## Phase 1: MVP

| # | Stage | What gets built | Done when | Needs from Jason |
|---|---|---|---|---|
| 1 | Foundations | First commit, private GitHub repo, Python package skeleton, tests and linting in CI, local Postgres for development | CI passes on a pull request | Create the GitHub repo |
| 2 | Infrastructure | Terraform corrected to match the design: private database with IAM login (D21), personal documents bucket (D19) | `terraform apply` succeeds and CI can deploy | Run the bootstrap and first apply; set GitHub variables; add the Anthropic key and $30 spend limit |
| 3 | Database | `jobsvc.db` models, first migration, container image, `migrate` job | The migration runs in GCP | – |
| 4 | Ingest | Greenhouse, Lever and Ashby connectors, deduplication, open/closed tracking, run against a short hand-picked company list (the start of the seed list, D16) | Jobs from real boards are stored and refresh correctly | Suggest some companies to start with |
| 5 | Pre-filter | Preferences file, title, location and pay rules, ignore list, geocoding | Rejected jobs show a correct reason | **Title list per resume type (D25)** |
| 6 | Tagging and enrichment | LLM client, spend ledger with the cap, company tagging, industry gate, job enrichment (D23, D32) | Spot-checked results are right, and the cap stops spending in a test | Review the tags on a sample of companies |
| 7 | Profiles and ranking | Resume parsing to YAML, embeddings, scoring, reranking (D20, D33) | The top jobs look right to Jason | Upload the resume PDFs; review the YAML |
| 8 | Digest and daily run | Gmail sending, digest layout, health footer, daily schedule, failure alerts (D14, D22, D27) | A digest arrives daily for a week without help | **Figma design (D27)**; approve the Gmail sign-in |
| 9 | Company discovery | Common Crawl search, other discovery sources, Workable and SmartRecruiters connectors, custom careers pages, weekly mode (D16) | The full universe runs daily within budget | Review companies with unknown industries |

After stage 8 the service is usable. Stage 9 widens what it searches.

## Phase 2: dashboard and more sources
1. Dashboard API and sign-in.
2. Dashboard pages: full ranking, score breakdowns, applied/dismiss/ignore buttons, industry assignment (D28).
3. Feedback adjusting the ranking.
4. Job-alert emails from Gmail, then aggregators and niche boards.

## Phase 3: apply assist
1. Decide how tailoring works with PDF resumes (open question in the design doc).
2. Q&A bank and cover letters.
3. Browser extension for autofill.

## What can overlap
- Stage 2 only needs the GitHub repo from stage 1. The models and migration in stage 3, and all of stages 4–7, can be developed against the local database, so a delay in the GCP setup doesn't block them.
- Stage 5 can be built with placeholder titles, and stage 8 with a plain layout, if Jason's inputs aren't ready.

## Check early
These could force a design change, so test them before the stage that depends on them:
- **Gmail sign-in (before stage 8):** sending keeps working past 7 days with the app "In production" but unverified, and the read permission Phase 2 needs is allowed (D14).
- **Cloud SQL Studio (during stage 2):** it can reach a private-only database; otherwise there is no way to run one-off queries until the dashboard exists (D21).
- **Common Crawl (before stage 9):** a small trial shows how many company boards it really finds (D16).
- **LLM volumes (from stage 6):** compare the spend ledger with the estimates in the design doc before widening in stage 9.
