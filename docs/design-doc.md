# Job Search Service — Design Doc (v0.7)

_Last updated: 2026-12-17. Source of truth was the claude.ai project "Resume Auromation"; this repo copy is now the working version. As of 2026-12-03 all files sit directly at the repo root (`job-matching-applying-service/`), no longer under `job-search-service/`._

## Where we stopped (2026-12-17)
- **Phase:** design for Phase 1 is complete; ready to build. No application code yet.
- **Decided:** D1–D33 (table below). The Data model draft has been reviewed.
- **Pick up with:** stage 1 in [build-order.md](build-order.md).
- **Waiting on Jason (not blocking the first build steps):** the `titles` map (D25) and the digest Figma design (D27).
- **Known gap between doc and code:** `infra/terraform/sql.tf` still has a public IP and a password user; D21 requires replacing it (see Data access).

## Goal
A personal service that finds open roles fitting Jason's four resume variants and preferences, ranks them, and speeds up preparing applications. Pure utility: optimize for low cost, low maintenance, high performance, easy applying to jobs.

## Decisions so far
| # | Decision | Status |
|---|---|---|
| D1 | Ranking system, not binary match/no-match | Decided |
| D2 | No post-submission tracking (only an "applied" flag so jobs aren't re-suggested) | Decided |
| D3 | Pure utility: functionally optimal, cheap stack | Decided |
| D4 | Runs on GCP (new project, to be set up) | Decided |
| D5 | Locations: Ohio south of I-70, Columbus metro, Cincinnati metro, Dayton metro, Athens OH county, Pittsburgh metro, US remote | Decided |
| D6 | Industries: creative tech, energy, politics. _Amended by D23/D24/D31: industry is a hard gate, political-lean scoring is dropped, and clean/other energy are merged_ | Decided |
| D7 | Pay: **hard gate if the posted pay is clearly under $100K**; otherwise a ranking factor. Seniority is a ranking factor only | Decided |
| D8 | Apply automation: autofill, Jason clicks submit | Decided |
| D9 | **Budget ceiling: $60/month total.** LLM capped at $30, GCP infra ~$15, ~$15 headroom (see Budget) | Decided |
| D10 | Code on GitHub; CI/CD with GitHub Actions → GCP via Workload Identity Federation (no service-account keys) | Decided |
| D11 | Target seniority: mid-level and senior | Decided |
| D12 | LLM via the Anthropic API directly (not Vertex), so the Anthropic Console spend limit acts as a hard cap | Decided |
| D13 | Python 3.12 for the pipeline and the dashboard API, sharing one package that owns all database access (see Data access). TypeScript only for the Phase 3 browser extension, which talks to the dashboard API, never to the DB. Dashboard UI starts server-rendered (HTMX) | Decided |
| D14 | Daily digest sent via the Gmail API from Jason's own account (same OAuth setup as Phase 2 alert ingestion). The OAuth app is set to **"In production" without Google verification**: an app left in "Testing" gets refresh tokens that expire every 7 days. Jason clicks past the "unverified app" warning once. To confirm early: that this works for the restricted `gmail.readonly` permission Phase 2 needs | Decided |
| D15 | One daily Cloud Scheduler trigger runs a single `pipeline` Cloud Run job: ingest → pre-filter → enrich → rank → digest. **LLM steps use direct (synchronous) API calls, not the Batch API**, so a job found in a run can appear in that run's digest. _Amended 2026-12-17: batching would have delayed jobs at new companies by about three days (tag → enrich → rerank, one run each) to save roughly $6/month_ | Decided |
| D16 | **Company universe, not a hand-picked limit.** Discover as many companies as possible (see Company discovery) and check all their boards; the free pre-filter decides relevance. The hand-picked seed list only boosts ranking | Decided |
| D17 | **Out of scope:** companies with no posted roles (the "hidden job market"), outreach watchlists, and any outreach. The service only finds roles that are actually posted somewhere | Decided |
| D18 | Large enterprise ATSs (Workday, iCIMS, Taleo, SuccessFactors…), including big Columbus/Cincinnati/Pittsburgh employers: **best-effort only**, no dedicated connectors beyond what's cheap | Decided |
| D19 | **Personal documents live in a private GCS bucket**, never in git: original resumes, the profile YAMLs (D20), and the Phase 3 Q&A bank. Services read them from GCS at runtime. The GitHub repo is private; the preferences YAML (no contact details) stays in the repo | Decided |
| D20 | **Profiles are YAML**, one per resume variant, produced once by the LLM from the original resume and then reviewed/edited by Jason. **The original PDFs are the master copy**; the YAML is used only for matching and is never rendered back into a resume | Decided |
| D21 | **Database is private-IP only, IAM database auth, no passwords** (keeps the Data access design). Requires Terraform changes (see Data access). Accepted tradeoff: no direct database access from a laptop; migrations run as a Cloud Run job, ad hoc queries via the console or dashboard | Decided |
| D22 | **Observability:** a Cloud Monitoring alert on job failure or a missed run, a health footer in every digest, and flagging of sources that suddenly return zero postings (see Observability) | Decided |
| D23 | **Industry is a hard gate.** Only companies in a preferred industry (creative tech, energy, politics; list kept in the preferences YAML) are considered. Within those, each industry's weight adds to the score (all equal for now, D31). Dealbreakers are otherwise only the existing hard gates plus the company ignore list. **Unknown industry is kept** and flagged; Jason either assigns it a preferred industry (`industry_source = manual`) or ignores the company (D28) | Decided |
| D24 | **No political-lean judgment by the service.** Political companies (any lean) are shown like any other. Jason researches them himself; any company he rejects goes on the **company ignore list** and is never suggested again. Removes political tags, curated political lists and manual tag confirmation | Decided |
| D25 | **Title rules are a map in the preferences YAML**, `resume variant → list of title keywords`, filled in and extended by Jason over time | Decided |
| D26 | **Location weights:** Columbus, Cincinnati and Pittsburgh weighted equally | Decided |
| D27 | **Digest layout** follows a Figma design Jason will provide | Decided |
| D28 | **Company review actions:** for a flagged company (unknown industry, or any company Jason looks into), Jason either assigns an industry or ignores it. Ignored companies go on the single **ignore list** (same list as D24). Phase 1: done by editing `company_industry` / `company_ignore` in the preferences YAML; Phase 2: dashboard buttons write to the DB | Decided |
| D29 | **Location weights:** Columbus, Cincinnati, Pittsburgh, Ohio south of I-70 and US remote all weighted equally (extends D26) | Decided |
| D30 | **No seniority titles are dropped by the pre-filter** (keeps D7): junior and principal/staff get a soft ranking penalty. Only `title_exclude` drops titles (e.g. intern) | Decided |
| D31 | **Three industries, each with a written definition** in the preferences YAML that the LLM uses when tagging: **creative tech**, **energy** (clean and other energy merged; no clean preference), **politics** (incl. politics-focused news organizations such as The Bulwark, Politico, The Atlantic). All weighted equally for now | Decided |
| D32 | **LLM model per step:** Haiku 5.5 for company tagging, job enrichment and custom careers pages; Sonnet 5.5 for rerank; Opus 5.5 for resume parsing and Phase 3 apply assist (see LLM models) | Decided |
| D33 | **Rerank cap: 20 jobs per day**, taken in cheap-score order. Jobs past the cap keep their cheap score and compete again the next day | Decided |

## Pipeline
`Profile → Sources → Ingest → Pre-filter → Enrich → Rank → Review → Apply assist`

### 1. Profile
- Four resume variants: Data Platform/Streaming, Data Engineer, Platform/DevOps, Backend SWE. Front-end is a low-priority stretch, off by default.
- **Profile YAML (D20):** a one-time LLM step turns each original resume into `profiles/<variant>.yaml` (skills with years, titles, domains, highlights). Jason reviews and edits it; from then on the YAML is what matching uses. Re-running the parse is manual, when a resume changes.
- **Storage (D19):** `gs://<project>-personal/` holds `resumes/` (originals), `profiles/` (YAML) and, in Phase 3, `qa-bank/`. Uniform access, public access prevention, object versioning on. The pipeline service account reads only; Jason edits through the console or `gcloud storage cp`.
- Preferences file (YAML in repo), sketch:
  ```yaml
  titles:            # D25: resume variant -> title keywords; Jason fills in over time
    data_platform: []
    data_eng: []
    platform_devops: []
    backend: []
  title_exclude: []  # e.g. sales, recruiter, intern
  industries:        # D23 hard gate; D31 definitions (given to the LLM when tagging)
    creative_tech:
      weight: 1.0
      description: Tools and platforms for making or distributing creative work, e.g. music, audio, games, film/video, design, digital media, creator platforms.
    energy:
      weight: 1.0
      description: Any energy company, clean or not, e.g. solar, wind, storage, grid, EV charging, efficiency, carbon removal, climate software, utilities, oil and gas, nuclear, energy trading/software.
    politics:
      weight: 1.0
      description: Campaigns, political tech and data firms, advocacy groups, civic tech, polling, and news organizations focused on politics (e.g. The Bulwark, Politico, The Atlantic). Any political lean.
  locations:         # D26, D29: all equal
    columbus: 1.0
    cincinnati: 1.0
    pittsburgh: 1.0
    ohio_south_i70: 1.0
    us_remote: 1.0
  seniority: [mid, senior]
  pay_floor_usd: 100000
  company_industry: {}  # D28: manual industry for flagged companies, e.g. "Acme": creative_tech
  company_ignore: []    # D24/D28; Phase 2 moves this to the DB (see Data model)
  company_boost: []  # seed list (D16)
  ```

### 2. Sources
- **Tier 1: public ATS job-board APIs** (Greenhouse, Lever, Ashby, Workable, SmartRecruiters). Driven by the **company universe** (D16, see Company discovery). The curated seed list organized by target industry is a ranking boost, not the limit.
- **Tier 1b: company careers pages** without an ATS behind them: schema.org `JobPosting` JSON-LD first (no LLM), LLM extraction only as a fallback and only when the page's content hash changes.
- **Tier 2: aggregators and niche boards.** General: Adzuna, JSearch (Google Jobs), HN Who's Hiring. Niche (to verify during build): climate job boards (e.g. Climatebase), political tech/data job boards (any lean, D24).
- **Tier 3: LinkedIn/Indeed.** No scraping. Ingest their job-alert emails via the Gmail API, plus a "save this job" browser button.

### Company discovery (D16)
Goal: find every company that might post a fitting role, including roles posted only on the company's own careers page (most of those are really ATS boards behind the page; the rest are custom pages, handled by Tier 1b). Runs **weekly**, as a weekly mode of the `pipeline` job (D15 unchanged).

**Company statuses:** `candidate → careers page found (ATS + board ID, or custom page URL) → watched daily`. Companies where no careers page can be found stay `candidate` and are retried occasionally; nothing else is done with them (D17).

**Discovery sources (free or near-free):**
| Source | What it gives |
|---|---|
| Common Crawl URL index | Every public board URL on Greenhouse, Lever, Ashby, Workable, and `*.myworkdayjobs.com`, which adds up to tens of thousands of companies. Biggest single gain in coverage |
| Companies seen in aggregators | Companies seen in Adzuna, JSearch, HN Who's Hiring and LinkedIn/Indeed alert emails are added and matched to their own board, so the service watches the board directly from then on |
| VC portfolio job boards | Getro/Consider boards of climate, creative-tech and political-tech investors (e.g. Lowercarbon, Energy Impact Partners, Breakthrough Energy Ventures, Higher Ground Labs). Political-tech investors of any lean (D24) |
| Regional ecosystem lists | Columbus (Rev1 Ventures, One Columbus), Pittsburgh (Innovation Works / AlphaLab, Pittsburgh Technology Council), Cincinnati (CincyTech) |
| Industry directories | Clean energy trade association member lists (e.g. SEIA, ACORE), DOE/ARPA-E grant recipients, Climatebase company directory |
| DOL H-1B salary filings | Employers that hire data/platform/backend roles, with pay data (also useful for the pay ranking) |

Exact sources to be verified during the build.

**Finding each company's careers page:** (1) try board IDs on the main ATSs built from the company name and domain (free JSON lookups); (2) fetch the company's site and `/careers` page and detect an embedded ATS; (3) otherwise treat it as a custom page (Tier 1b). Enterprise ATSs stay best-effort (D18).

**Cost control:**
- Checking boards is free JSON polling, with requests spaced out politely and caching headers used where a site supports them.
- **Classify companies only when needed:** a company's industry is set (seed list first, then a cheap LLM call, cached per company) only once it has at least one posting that survives the title/location/pay checks. Most of the universe never costs an LLM call.
- **Industry gate before job enrichment (D23):** company classification happens first; jobs at companies outside the preferred industries are dropped before any per-job LLM call. This is the biggest LLM saving in the design.

### 3. Ingest
- Normalize to a canonical `job` schema; dedupe on company, normalized title, location, and a description near-duplicate hash.
- Track `first_seen` / `last_seen` and mark jobs closed when they drop off the source.

### 4. Pre-filter (free, no LLM)
This is the main cost control, so it runs before any LLM call.
- Title filter: keep titles matching the `titles` map (D25); drop `title_exclude` matches.
- Location gate (geo rules below) using structured location fields where present.
- Pay gate where pay is parseable from structured fields (see D7 rules).
- Company ignore list (D24, D28).
- Industry gate (D23) once the company is classified (classification itself is the one cheap, per-company LLM step; see Company discovery).

### 5. Enrich (LLM)
- Only for postings that survive the pre-filter. Each posting is enriched once and cached.
- Extract: required/preferred skills, years of experience, seniority, pay range, remote policy (incl. US-state restrictions), location(s), sponsorship.
- Company-level classification (industry, sub-industry) runs earlier, as part of the pre-filter (D23). No political tagging (D24).
- Haiku 5.5 with direct calls and prompt caching (D15, D32).

### 6. Rank (D1, D7, D11)
Only true impossibilities are hard gates. Everything else is a weighted score.

**Hard gates (excluded):**
- Location not eligible (see geo rules) and not US-remote.
- Remote but restricted to states/countries Jason can't work from.
- **Pay clearly under $100K**: the top of the posted range (annualized) is below $100K. Postings with **no pay listed are kept** and scored neutral on pay. Ranges that straddle $100K are kept.
- Company classified into a non-preferred industry (D23), or on the ignore list (D24, D28). Unknown industry is **not** a gate: kept, flagged, industry score neutral.
- Posting closed, or already marked applied or dismissed.

**Score (0–100), weighted sum of:**
| Factor | Notes | Starting weight |
|---|---|---|
| Resume fit | Best of 4 variants: embedding similarity + LLM rerank of top N | 40 |
| Industry fit | Within preferred industries only (D23): weights from the preferences YAML (creative tech / energy / politics, equal for now, D31). Unknown industry = neutral | 20 |
| Seniority fit | Mid/senior = full credit; junior and principal/staff+ = soft penalty, never excluded (D30) | 15 |
| Pay | Higher = better above $100K; unknown = neutral | 10 |
| Location preference | Weights among eligible options from the preferences YAML; Columbus = Pittsburgh (D26) | 10 |
| Freshness | Newer postings rank higher | 5 |

- Each job shows its score breakdown, best-fit resume variant, a 2–3 sentence rationale, and gaps.
- LLM rerank runs only on **newly eligible** jobs that land in the top 20 by cheap score each day (D33), not the whole backlog. It uses Sonnet 5.5 (D32).
- Feedback (apply / skip / "never this company" / "more like this") adjusts weights and company priors over time.
- Results are presented as a ranked list. Bands like "Top picks / Worth a look / Long shots" are display only, never filters.

### Geo rules (D5)
Geocode each posting location to lat/lon (free US Census geocoder, cached per location string), then eligible if any of:
1. In the **Columbus MSA** (county list).
2. In the **Pittsburgh MSA** (county list).
3. In **Ohio and south of I-70**: point-in-polygon against a polygon built from the I-70 alignment across Ohio (from Census TIGER / OSM) and the state's southern border. Covers e.g. Cincinnati, Dayton, Athens. Counties split by I-70 are handled by the polygon, not by county lookup.
4. **US remote** with no conflicting state restriction.

### 7. Review
- Daily digest (email) with the top ~15 by score, plus a small web dashboard to browse the full ranking, see breakdowns, and give feedback.
- Digest layout follows Jason's Figma design (D27), plus the health footer (D22).

### 8. Apply assist (D2, D8)
- On approve: pick the resume variant, make bounded tailoring (reorder/emphasize, never fabricate), draft a cover letter, and answer screening questions from a saved Q&A bank.
- **Open (Phase 3):** the masters are PDFs (D20), which can't be cleanly edited. Tailoring therefore either (a) produces suggested edits that Jason applies in the file the PDF was made from, or (b) is dropped in favor of uploading the matching variant unchanged plus a tailored cover letter. Decide before Phase 3.
- Browser-extension autofill for Greenhouse/Lever/Ashby forms (others best-effort). **Jason reviews and clicks submit. The service never submits.**
- Mark the job `applied`. No tracking after submission.

## LLM models (D32)
| Step | Model | Est. $/month |
|---|---|---|
| Company industry tagging | Haiku 5.5 (`claude-haiku-5-5`) | ~$0.30 |
| Job enrichment | Haiku 5.5 | ~$2 |
| Custom careers pages (Tier 1b fallback) | Haiku 5.5 | ~$1 |
| Rerank, rationale and gaps | Sonnet 5.5 (`claude-sonnet-5-5`) | ~$10 |
| Resume → profile YAML | Opus 5.5 (`claude-opus-5-5`) | ~$0.40 once |
| Cover letters, screening answers (Phase 3) | Opus 5.5 | ~$6 |

- **Total:** ~$13/month in Phase 1, ~$19 with Phase 3, against the $30 cap.
- **Volume assumptions (guesses; replace with real ledger data after the first weeks):** 100 jobs enriched/day, 20 reranked/day, 500 changed custom pages/month, 1,000 new companies/month, 40 applications/month.
- **Prices used (per million tokens, input / output, checked 2026-12-17):** Haiku 5.5 $0.10 / $0.50 for prompts up to 100K tokens (5x that above); Sonnet 5.5 $2 / $10; Opus 5.5 $4 / $20.
- **Rerank check:** compare Sonnet and Opus on a sample of real jobs early on. Opus for every rerank would be ~$19/month, bringing the total to ~$28, too close to the cap.
- Model IDs live in configuration, so a step can change model without a code change.

## Data access (D13)
- **One shared package (`jobsvc.db`)** holds the typed models and a repository layer. No raw SQL outside it. Schema changes go through Alembic migrations.
- **Protection at the database (D21):** Cloud SQL with IAM database auth (no passwords), no public IP, and one DB role per service:
  - `pipeline`: writes everything except `job_user_state` and `feedback`, which it only reads.
  - `dashboard`: reads everything; writes only `job_user_state` (applied/dismissed/saved) and `feedback`.
- **Networking:** private services access (VPC peering) for Cloud SQL; Cloud Run jobs and services use **Direct VPC egress** to reach it. No extra cost.
- **Migrations** run as a `migrate` Cloud Run job (Alembic) before each deploy, since a private-IP database can't be reached from a laptop. The first migration also runs `CREATE EXTENSION vector`. Ad hoc queries: Cloud SQL Studio in the console (to verify it works with private IP).
- **Terraform changes required:** the current `sql.tf` has a public IP and a password `app` user, and that password ends up in Terraform state. Replace with: VPC + private services access, `ipv4_enabled = false`, IAM auth enabled, IAM DB users for the `pipeline` and `dashboard` service accounts, and remove `random_password` / `google_sql_user.app`.
- **HTTP contract:** the dashboard API (with an OpenAPI spec) is the only way non-Python clients, such as the browser extension, reach the data.

**Growth trigger: build a data API first.** If the project grows to more consumers of the data (another service, another language, other people or tools), the first step before that expansion is to put a dedicated data API in front of Postgres, built from the `jobsvc.db` repository layer, and move every consumer onto it. Until then, the shared package is the contract.

## Data model (draft, for review)
Postgres 16 + pgvector. All tables have `created_at` / `updated_at`. Personal documents are **not** in the database (D19); only their GCS paths and content hashes are.

**Companies and sources**
| Table | Purpose | Key columns |
|---|---|---|
| `company` | The company universe (D16) | `name`, `normalized_name` (unique), `domain`, `status` (candidate / careers_found / watched / inactive), `industry`, `sub_industry`, `industry_source` (seed / llm / manual), `industry_confidence`, `seed_boost`, `ignored` (D24/D28; Phase 2 source of truth for the ignore list, seeded from the YAML), `needs_review` (unknown industry), `classified_at` |
| `company_discovery` | Where each company was found (provenance; one row per source) | `company_id`, `source` (common_crawl / aggregator / vc_board / regional / directory / h1b), `source_ref`, `seen_at` |
| `careers_source` | Each board or careers page to check | `company_id`, `kind` (greenhouse / lever / ashby / workable / smartrecruiters / workday / custom), `board_id` or `url`, `status` (active / dead), `etag`, `last_modified`, `content_hash` (custom pages), `last_polled_at`, `last_success_at`, `consecutive_failures`, `last_job_count` |

**Jobs**
| Table | Purpose | Key columns |
|---|---|---|
| `job` | One posting from one source | `source_id`, `external_id` (unique together), `company_id`, `url`, `title`, `normalized_title`, `description` (stored only if it passes the pre-filter), `description_simhash`, `remote_flag`, `posted_at`, `first_seen`, `last_seen`, `closed_at`, `prefilter` (passed / rejected), `prefilter_reason`, `pay_min` / `pay_max` / `pay_period` (structured, if the source gives it), `canonical_job_id` (self-reference: duplicates point to the copy that is ranked) |
| `location` | Geocode cache, one row per distinct location string | `raw_text` (unique), `lat`, `lon`, `state`, `county_fips`, `region` (columbus / pittsburgh / ohio_south_i70 / other / unknown), `geocoded_at` |
| `job_location` | Postings often list several locations | `job_id`, `location_id` |
| `enrichment` | LLM extraction, once per job (cached) | `job_id` (PK), `model`, `prompt_version`, typed fields used by gates: `seniority`, `pay_min_annual`, `pay_max_annual`, `remote_policy`, `allowed_states[]`, `sponsorship`; `skills_required[]`, `skills_preferred[]`, `years_required`; `raw` (jsonb) |

**Matching and ranking**
| Table | Purpose | Key columns |
|---|---|---|
| `profile_variant` | Pointer to each profile YAML in GCS | `key` (data_platform / data_eng / platform_devops / backend), `gcs_path`, `content_hash`, `active` |
| `embedding` | Vectors for jobs and profile variants | `owner_type` (job / profile_variant), `owner_id`, `model`, `content_hash`, `vector` (pgvector, dimension set by the Vertex model) |
| `score` | Latest score per canonical job (overwritten on re-score) | `job_id` (PK), `total`, `components` (jsonb, per factor), `best_variant_id`, `rerank_score`, `rationale`, `gaps`, `weights_version`, `scored_at` |
| `scoring_weights` | Versioned weights, adjusted by feedback | `version`, `weights` (jsonb) |

**Jason's actions** (the only tables the dashboard writes)
| Table | Purpose | Key columns |
|---|---|---|
| `job_user_state` | Applied / dismissed / saved, so jobs aren't re-suggested (D2) | `job_id` (PK), `state`, `changed_at` |
| `feedback` | Apply / skip / never-this-company / more-like-this | `job_id` or `company_id`, `kind`, `note` |

**Operations**
| Table | Purpose | Key columns |
|---|---|---|
| `llm_spend_ledger` | Every LLM charge; month-to-date sum enforces the $30 cap (D9) | `at`, `purpose`, `model`, `input_tokens`, `output_tokens`, `cache_read_tokens`, `cache_write_tokens`, `cost_usd` |
| `pipeline_run` | One row per run; feeds the health footer and alerts (D22) | `mode` (daily / weekly), `started_at`, `finished_at`, `status`, `stats` (jsonb: per-connector counts, enriched, spend) |
| `digest` | What was emailed, so the next digest can mark "new since last time" | `sent_at`, `job_ids[]`, `gmail_message_id` |

Phase 2 adds `gmail_message` (processed alert-email IDs so emails aren't re-read). Phase 3's Q&A bank lives in GCS (D19), not here.

**Size check:** descriptions are stored only for postings that pass the pre-filter, so even a universe of tens of thousands of companies stays well inside the 10–20 GB disk.

## Observability (D22)
- **Failure alert:** Cloud Monitoring alert policy emails Jason when the `pipeline` job execution fails, or when no successful execution has happened in ~26 hours (missed run). Free tier.
- **Digest health footer:** one line per digest from `pipeline_run.stats`: postings ingested / passed pre-filter / enriched, LLM spend so far this month vs the $30 cap, and any flagged sources.
- **Zero-postings flag:** a single company dropping to zero postings is normal, so the check runs per **connector**: if a connector (e.g. all Greenhouse boards) returns zero postings or mostly errors when it normally returns many, it is flagged in the footer and the alert. A custom careers page whose extraction suddenly yields zero is flagged individually.

## GCP infrastructure (D4)
| Need | Service |
|---|---|
| Scheduled pipeline | Cloud Run **jobs** triggered by Cloud Scheduler |
| Database | Cloud SQL for Postgres 16, db-f1-micro, Enterprise edition, zonal + pgvector |
| Dashboard / API | Cloud Run service, single-user auth (IAP or Google sign-in) |
| Secrets | Secret Manager (external keys added by hand, never in Terraform state) |
| Personal documents | Private GCS bucket `<project>-personal` (D19) |
| Monitoring | Cloud Monitoring alert policies (D22) |
| Networking | VPC + private services access for Cloud SQL; Direct VPC egress from Cloud Run (D21) |
| LLM | Anthropic API (D12) |
| Embeddings | Vertex AI embeddings |
| Gmail alert ingestion | Gmail API (OAuth, read-only, label-filtered) |
| Container images | Artifact Registry with cleanup policy |
| Infra as code | Terraform, state in a versioned GCS bucket |
| CI/CD | GitHub Actions + Workload Identity Federation; plan on PR, apply on main |

Bootstrap order: create project + billing → budget alert → Terraform state bucket (bootstrap.sh) → first `terraform apply` locally (creates WIF) → GitHub repo variables → CI takes over → first Cloud Run job.

**Status:** bootstrap script, Terraform skeleton (APIs, WIF, service accounts, Artifact Registry, Cloud SQL, secrets) and the GitHub Actions terraform workflow are drafted but not yet validated with `terraform plan`. Cloud Run jobs + Scheduler come with the first container image.

## Budget (D9): $60/month
| Bucket | Cap | Enforcement |
|---|---|---|
| LLM (Anthropic) | $30 | Anthropic Console monthly spend limit (hard stop) + app spend ledger: when month-to-date LLM spend reaches the cap, LLM steps are skipped and jobs are ranked on the cheap score only |
| GCP infra | ~$15 | Cloud SQL ~$8–12 is the main fixed cost; rest near free tier |
| Headroom | ~$15 | Paid aggregators (e.g. JSearch) only if there's room |

- The GCP budget only sees GCP spend (Anthropic and paid aggregators bill separately), so it is set to the GCP bucket, **$15**, not the $60 total. Alerts at 50%, 90%, 100% actual and 100% forecasted. These **alert only**; they don't stop spend.
- The first-run backlog (~$6 LLM once, assuming 10,000 companies and 3,000 jobs) counts against the $30 LLM cap.

## Cost estimate (rough, Dec 2026)
| Item | Est. $/month | Notes |
|---|---|---|
| LLM: tagging, enrichment, custom pages | ~$3–4 | Haiku 5.5. Scales with new postings/day that survive the pre-filter |
| LLM: rerank (max 20/day) | ~$10 | Sonnet 5.5. Biggest LLM cost, bounded by the cap (D33) |
| LLM: apply assist (Phase 3) | ~$6 | Opus 5.5. Scales with applications/month (40 assumed) |
| Cloud SQL (smallest tier) | ~$8–12 | Largest fixed cost; always-on |
| Cloud Run, Scheduler, Secret Manager, Artifact Registry | ~$0–3 | Mostly within free tiers at this scale |
| Geocoding, Tier 1 ATS APIs, Adzuna | ~$0 | Free / cached |
| Paid aggregators (e.g. JSearch), if used | $0–5 | Only within headroom |

New GCP accounts get free trial credits, which should cover the first months of infra.

## Phases
1. **MVP**: GCP bootstrap, profiles + preferences, Tier 1 sources for the company universe (Common Crawl ATS enumeration + seed list), pre-filter, enrich, rank, daily digest.
2. Dashboard + feedback loop, Tier 2 sources, Gmail alert ingestion.
3. Apply assist: tailoring, Q&A bank, autofill extension.

## Open design questions
1. Phase 2: dashboard sign-in (Cloud Run built-in IAP if it works without a load balancer, otherwise app-level Google sign-in).
2. Phase 3: tailoring with PDF masters (see Apply assist).

## Next steps
**Jason:**
- Fill in the `titles` map (D25).
- Provide the digest Figma design (D27).
- Run bootstrap + first terraform apply; set GitHub variables; set the Anthropic spend limit ($30).

**Build:** see [build-order.md](build-order.md).
