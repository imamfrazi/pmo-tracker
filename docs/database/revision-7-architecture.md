# PMO Tracker database architecture — Revision 7

Phase 3 · Supabase Foundation. The canonical PMO Tracker PRD v1.1 Final is the product source of truth in restricted project context. The [public specification](../product/public-product-specification.md) summarizes the product for contributors. R7 combines the original [R6 migration](../../supabase/migrations/20261229125525_init_pmo_tracker_schema.sql) and the [R7 increment](../../supabase/migrations/20261230160349_protect_technical_columns_and_link_reviews.sql). Local PostgreSQL 17.12 validation is complete. Hosted Development R7 has been applied and validated. See the [Hosted Development acceptance](validation-report.md#hosted-development-acceptance).

## Entity relationships

```mermaid
erDiagram
    AUTH_USERS ||--o| PROFILES : "Auth identity"
    PROFILES ||--o{ PROJECTS : "pm_id"
    PROFILES ||--o{ WEEKLY_PERIODS : "created_by"
    PROFILES ||--o{ WEEKLY_PERIOD_PROJECTS : "assigned_pm_id"
    PROJECTS ||--o{ WEEKLY_PERIOD_PROJECTS : "snapshotted project"
    WEEKLY_PERIODS ||--o{ WEEKLY_PERIOD_PROJECTS : "reporting scope"
    WEEKLY_PERIOD_PROJECTS ||--o| WEEKLY_UPDATES : "period, project, assigned PM"
    WEEKLY_UPDATES ||--o{ PMO_REVIEWS : "review decisions"
    PROFILES ||--o{ PMO_REVIEWS : "reviewer_id"
    PROJECTS ||--o{ ACTION_ITEMS : "direct project"
    WEEKLY_UPDATES o|--o{ ACTION_ITEMS : "optional update in same project"
    PROFILES ||--o{ ACTION_ITEMS : "owner_id and created_by"
    WEEKLY_PERIODS ||--o{ WEEKLY_PRIORITIES : "period focus"
    PROFILES ||--o{ WEEKLY_PRIORITIES : "created_by"
    PROJECTS ||--o{ PROJECT_DOCUMENTS : "document references"
    PROFILES ||--o{ PROJECT_DOCUMENTS : "created_by"
    PROFILES ||--o{ ACTIVITY_LOGS : "actor_id"
    PROFILES ||--o| INITIAL_LEAD_BOOTSTRAP_LOG : "private bootstrap marker"
```

The ERD shows foreign-key relationships. `activity_logs.entity_type/entity_id` identify an audited entity without a polymorphic FK. Private `review_correction_tokens` use a transaction ID, backend PID and update UUID as the primary key and bind to an actor. The guarded workflow validates and consumes the token. The private bootstrap log uses an identity primary key and a unique singleton index.

## Constraints and indexes

There are 10 public tables and two private tables, with 50 validated constraints across them. These comprise 12 primary keys, 19 foreign keys, seven unique constraints, 11 checks and one GiST exclusion constraint. All foreign keys use `NO ACTION`; profile provisioning supplies the Auth UUID, while other public object IDs use database-generated UUIDs.

| Table | Additional checks, uniqueness and key relationships | Explicit secondary indexes |
|---|---|---|
| `profiles` | Unique email, FK to `auth.users`, role enum enforced by check | — |
| `projects` | Unique project code. Segment B2B/B2G, health green/yellow/red, phase discovery/development/maintenance/discontinue. Project guard validates assignment. | PM, segment, health, phase |
| `weekly_periods` | Positive week number, end on or after start, draft/open/closed. Inclusive GiST date-range exclusion rejects even one shared day. | Creator |
| `weekly_period_projects` | Unique period/project pair and unique period/project/assigned-PM tuple | Period/assigned PM, project, partial required-scope index by assigned PM/period |
| `weekly_updates` | Unique period/project and unique ID/project. Composite FK uses period/project/PM to bind writes to the snapshot. Status is draft/submitted/revision_required/reviewed. | Period/PM/status, project |
| `pmo_reviews` | Immutable decisions reviewed/revision_required linked to update and reviewer | Update, reviewer |
| `action_items` | Open/in_progress/done. Composite FK ensures a linked update belongs to the same project. A standalone action can omit the update. | Creator, owner, project/owner/due/status, update |
| `weekly_priorities` | Priority number 1–5, unique number per period | Period |
| `activity_logs` | Actor FK, append-only and trusted actor guard | Actor, entity type/ID |
| `project_documents` | Project and creator FKs. Document payload is an external URL. | Project, creator |

The 18 public secondary indexes and the private bootstrap singleton index account for 19 explicit indexes. Twenty constraint-backed indexes bring the total to 39. The migrations define the exact DDL, constraint names, trigger bindings and policy predicates. Authorized maintainers can consult the validated catalog through the [evidence reference](evidence/README.md).

## Authorization and write boundaries

All 10 public tables have RLS, with 18 policies addressed to `authenticated`. The application role is read from the active profile associated with `auth.uid()`. Platform `anon` has no application data grants. A suspended or unprovisioned identity has no application scope even if its Auth token remains valid.

| Role | Read scope | Write scope |
|---|---|---|
| Lead PMO (`lead_pmo`) | Portfolio, reporting, profile administration and audit | Portfolio and health, profile provisioning, period and scope, review and correction, actions, priorities and documents |
| PM (`pm`) | Currently assigned project, actions and documents. Historical reporting and review scope follow the immutable period snapshot. | Create or edit an owned draft or returned report in an open period. Submit or resubmit via RPC. |
| Viewer (`viewer`) | Broad portfolio and reporting, including review, priorities, actions and documents. Audit is Lead-only. | — |

ACLs are a separate gate. Lead direct writes use approved columns on `projects`, `profiles`, draft `weekly_periods`, `action_items`, `weekly_priorities` and `project_documents`. R7 removes blanket project INSERT/UPDATE and profile INSERT. Portfolio clients supply business fields only. Lead provisioning supplies the Auth UUID, name, email, initial role and activation; later access changes go through RPC. Profile direct update is limited to name and email. IDs and timestamps follow their database defaults and triggers. For `weekly_updates`, identity and initial report content are explicit INSERT fields subject to snapshot RLS, while UPDATE only permits report date and content fields. State transitions, submitted time and audit are database-controlled. Direct DELETE is granted only for periods and is restricted to an independent draft. Document deletion is RPC-only.

The `private` schema is excluded from the Data API. The 33 application functions include 21 `SECURITY DEFINER` functions; owner and fixed `search_path` were verified. Five internal policy helpers have narrow `authenticated` EXECUTE grants. The private R7 proof helper has no client EXECUTE grant. PostgreSQL owner access and Supabase `service_role` default ACLs are administrative trust boundaries. Keep administrative credentials server-side and audit effective ACLs, inheritance and reachable `SET ROLE` paths on every target.

## RPC contracts

| RPC | Caller and effect |
|---|---|
| `manage_profile_access` | Lead updates role/activation, preserves the last active Lead and blocks PM deactivation with unresolved assignments or required open reports. |
| `open_weekly_period` | Lead snapshots active project assignments and opens a draft period. |
| `add_project_to_open_period` | Lead explicitly includes an eligible project with a reason. |
| `close_weekly_period` | Lead closes an open period with no submitted or revision-required reports outstanding. Drafts and missing reports can remain. |
| `submit_weekly_update` | Active PM for that snapshot submits or resubmits a complete report in an open period. |
| `review_weekly_update` | Lead records reviewed/revision-required on a submitted report in an open period. |
| `correct_reviewed_weekly_update` | Lead applies a substantive correction to a reviewed report with a reason, preserving reviewed status. |
| `delete_project_document` | Lead removes an external document reference and records the deletion. |
| `get_reporting_project_metadata` | Lead and Viewer see full period scope. A PM sees only their snapshot assignments. Returns six fields with report scope and current portfolio code/name/health. |

## Reporting, audit and transactions

1. A Lead opens a draft period. Each eligible active project receives a required scope row with its assigned PM at that time. Reassignment changes current portfolio visibility while existing snapshot scope stays fixed. `discontinue` projects remain in history and are excluded from new scope.
2. The PM inserts a draft, then submits or resubmits through the RPC. Required content is checked and a versioned `report_v1` event records relevant before/after values. Draft edits do not issue versions.
3. The Lead requests revision or marks the submission reviewed. An immutable review row and its audit event share a review UUID. In R7 the event also records `report_version`. Corrections record `previous_report_version`, the resulting `version`, and a new review UUID. The transaction-scoped token permits only the guarded correction.
4. Security and workflow triggers account for 40 bindings. Statement guards coordinate writers and revalidate the actor. Row guards enforce dates, assignment, period and report transitions. Attribution triggers set creator fields, while update triggers maintain timestamps. Business audit triggers cover direct writes. RPCs own their workflow events. Historical review, snapshot, audit and bootstrap protections reject forbidden writes, including relevant TRUNCATE paths.
5. Audit insertion validates actor identity. A failure aborts the business mutation. The first Lead uses the separately authorized private bootstrap marker. Existing audit and review rows retain their original content. R7 checks version numbering and the current report against the latest evidence. It does not verify the content of every earlier link. Missing or unprovable current provenance blocks review or correction.

Use the short `READ COMMITTED` workflow and lock order in the [R7 decisions](revision-7-decisions.md). Directed upgrade and reversed lock order can produce `40P01`. Retry only a fully rolled-back, replay-safe transaction after reauthorization and state refresh. Reporting compliance and Review Completion remain distinct. The latter KPI denominator is still a product decision.
