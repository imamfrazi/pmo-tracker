# PMO Tracker — Public Product Specification

PMO Tracker is a responsive web application for monitoring a project portfolio, collecting weekly project updates and following up on risks and decisions. It gives Project Managers, Lead PMO users and management a shared view of delivery progress.

| Attribution | |
|---|---|
| Product Owner | Imam Fachrul Razi |
| Organization | Bitgroup Asia |

This specification is the sanitized public reference for contributors. The canonical PMO Tracker PRD v1.1 Final remains the product source of truth and is available through restricted project context. Maintainers confirm requirements that depend on that context before implementation.

## MVP modules

| Module | Purpose |
|---|---|
| PMO Dashboard | Summarize portfolio health and weekly reporting. Surface the weekly PMO focus. |
| Project Portfolio | View project status, assigned PM, health and links to supporting material. Lead PMO manages portfolio records and health. |
| Weekly PM Update | Draft and submit a weekly update for each project assigned to the PM in the reporting scope. Capture progress, issues or risks, and impact. |
| PMO Review & Action | Review submissions, request revisions, retain prior decisions and track follow-up actions. |

## Workflow and access

1. Lead PMO opens a reporting period. The database records the required projects and the PM assigned to each at opening. Eligible additions are explicit. Reassigning a project updates current portfolio access while its existing reporting snapshots retain the original assignments.
2. An assigned PM creates or edits a draft and submits it for review. Lead PMO can mark the submission reviewed or request a revision. Resubmission preserves prior review and audit entries.
3. A correction to a reviewed report follows the authorized Lead PMO workflow. Corrections preserve reviewed status and record the prior and resulting report versions.
4. Management users have read-only access to portfolio and reporting views within their role. Lead PMO has administrative and review permissions. PM users work within current assignments and the reporting snapshots that apply to them. Inactive profiles cannot perform application operations.

Reporting compliance and review completion are separate concepts. The Review Completion KPI denominator remains a Product Owner decision.

## Product and architecture boundaries

Jira remains the engineering execution and developer task management tool. PMO Tracker focuses on portfolio oversight, weekly reporting and PMO follow-up. It can link to Jira and supporting documents. Project health is maintained by Lead PMO.

The frontend uses React, TypeScript, Vite, Tailwind CSS, shadcn/ui and React Router. The database foundation uses Supabase PostgreSQL and Auth-backed profiles. Row-level security, explicit grants, guarded RPCs and audit events enforce application access and workflow transitions at the database boundary. See the [R7 architecture](../database/revision-7-architecture.md).

The project is in **Phase 3 — Supabase Foundation**. Local database Revision 7 sign-off is accepted. Hosted Development migration is **NOT APPLIED**. Frontend module routes are present as placeholders.
