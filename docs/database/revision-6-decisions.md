# PMO Tracker database decisions — Revision 6

Historical R6 design record for Phase 3, Supabase Foundation. R6 was applied and validated locally. R7 supersedes the R6 security gaps identified during G5. See the [validation report](validation-report.md) for actual results and G7 sign-off.

Product authority is the canonical PMO Tracker PRD v1.1 Final in restricted project context. The following decisions record the approved R6 implementation. See the [public specification](../product/public-product-specification.md) for contributor context.

## Product decisions

| Decision | Database behavior |
|---|---|
| A. Closing | Draft → Open → Closed. Reject close while any report is submitted or revision_required. Missing reports and drafts may remain. Preserve all obligations, including non-compliant ones. There is no reopen transition. |
| B. History | Keep one mutable update per project and period. Record the full submitted content on each submit, resubmit and reviewed correction, plus the previous version when available. Keep review decisions in append-only pmo_reviews. Draft saves do not create versions. |
| C. Reassignment | Current PM controls access to the portfolio, documents and action items. The active PM recorded at period opening or explicit inclusion owns reporting. Reassignment never rewrites snapshots. A limited reporting RPC provides project identity and current health. |
| D. Deletion | Only Lead PMO can delete an independent draft period. Reject dependencies including priorities and snapshots. Updates depend on snapshots. Retain non-cascading foreign keys. |
| E. Duration | Weekly cadence with flexible dates. Require end on or after start. Inclusive GiST exclusion rejects a shared day but permits adjacent ranges. |
| F. Correction | Lead only, including corrections of already reviewed history. Require a nonblank reason and at least one changed report value. Retain reviewed status. Append a review and an attributed version atomically. |
| G. Audit | RPCs own workflow events. Direct writes use triggers. No direct client audit DML. Event failure aborts the business statement. |
| H. PM access | Before demoting or deactivating a PM, reassign all non-discontinued projects and resolve every required open snapshot. Missing, draft, submitted and revision_required remain unresolved. Reviewed satisfies the reporting check. Closed periods do not block deactivation. No emergency override. |

Compliance counts submitted, revision_required and reviewed reports in snapshot scope. Review completion counts reviewed reports separately. Its KPI denominator remains an open Product Owner decision. R6 and R7 add no dashboard KPI computation or automatic changes to health.

## Resolution map

| Finding | Source control | Regression suite or scenario |
|---|---|---|
| F01 | Project creation and per-field changes for health, phase and PM | 001, 006 |
| F02 | Versioned report payload, separate resubmission and review events | 005 |
| F03 | Period lock plus outstanding check in guard_period_changes, review requires open | 003, CON-06/07 |
| F04 | Reject identical content before creating token, consume in a separate conditional, assert absence after update | 005, CON-08 |
| F05 | weekly_updates_read_scope evaluates the candidate row's project and period against the snapshot. No self-lookup for INSERT RETURNING. R5 failure not reproduced. | 004 |
| F06 | Profile lock and fresh actor lookup after transaction lock, state checks under target locks | CON-09 |
| F07 | Shared/exclusive transaction locks, isolation guard and unresolved PM check | 001, 002, CON-02/03/04/10/11/12 |
| F08 | Explicit internal EXECUTE revocations including token consumer, unchanged global defaults | 001 |
| F09 | added_to_scope references the returned snapshot UUID | 006 |
| F10 | get_reporting_project_metadata restricts fields and assignment | 004 |
| F11 | Direct-write audit triggers and existing RPCs have separate event ownership | 002, 003, 005, 006 |
| F12 | Active profile required, null-safe comparisons, role and ownership checks | 001, 004 |
| F13 | Statement guards prevent TRUNCATE on scope, updates, reviews and logs | 006, 007, 008 |
| F14 | Require non-whitespace content using PostgreSQL POSIX space classification, document clocks | 004, 005, 008 |

## Security and RPC contracts

Role names below refer to active application profiles. The SQL role authenticated has column/table grants and RLS, plus EXECUTE on five private policy helpers and nine public RPCs. Client access to private functions via the Data API remains disabled by the schema allowlist. Definer functions run as trusted postgres with search_path fixed to pg_catalog and explicit relation names. They rely on trusted JWT context, not caller-provided actor fields. The database owner can bypass RLS and change DDL. Never expose privileged credentials or a connection able to forge JWT settings to application users. Confirm actual owner, grants, role membership and exposed schemas during runtime review.

| Public RPC | Caller and arguments | Result and effect |
|---|---|---|
| manage_profile_access | Lead, profile UUID, role text, active boolean | void. Enforce last Lead and PM obligations. Identical requests create no change event. |
| open_weekly_period | Lead, period UUID | void. Snapshot every non-discontinued project and assigned PM in a draft period. |
| close_weekly_period | Lead, period UUID | void. Close open period subject to A. |
| add_project_to_open_period | Lead, period UUID, project UUID, nonblank reason | void. Include a non-discontinued project once with its locked assignment. |
| submit_weekly_update | Snapshot PM, update UUID | void. Draft or revision_required → submitted in an open period. Require key_updates, issue_risk and impact. |
| review_weekly_update | Lead, update UUID, reviewed or revision_required, optional notes | UUID of appended decision. Only submitted in open period. |
| correct_reviewed_weekly_update | Lead, update UUID, reporting date, key updates, issue/risk, impact, correction notes | UUID of new review. Notes remain nullable in signature for compatibility and are mandatory at runtime. Token binds transaction, backend PID, report and actor. |
| delete_project_document | Lead, document UUID | void. Audit document and project identity without URL. |
| get_reporting_project_metadata | Active caller, period UUID | Read-only rows with period_id, project_id, project_code, project_name, health, assigned_pm_id. Lead and viewer see full scope. PM sees own snapshot rows. Name, code and health come from the current master. |

Create a period by sending exactly period_name, week_number, start_date, end_date and submission_deadline. Omit id, status, created_by and timestamps. The same five fields can be edited while draft. Use opening and closing RPCs for transitions. The PM draft payload may contain period_id, project_id, pm_id, reporting_date, key_updates, issue_risk and impact. Only the last four may be edited directly.

## Audit and reconstruction

- [Bootstrap](lead-pmo-bootstrap.md) requires a trusted postgres session without a JWT, a nonblank change reference and an empty immutable singleton marker. Verify operator identity against the administrative audit record. Normal provisioning logs profile_created. Access changes log access_changed with role and activation deltas.
- Direct project writes log project_created or one health_changed, phase_changed or pm_reassigned per changed field. Draft period writes log period_created, period_updated or draft_deleted. Workflow events are opened, closed and added_to_scope.
- Action, priority and document triggers log a single creation or update event with the relevant changed fields. Owner, due date and status deltas are retained. Free-form descriptions and document URLs use change indicators. Document deletion belongs to its RPC. A timestamp-only update emits no event.
- Read activity_logs as Lead only. Select entity_type weekly_update and the update UUID. For submitted, resubmitted and corrected_reviewed_update, parse only JSON objects with format report_v1. Sort by numeric version within the update. The locked update serializes numbering. Each after contains reporting_date, key_updates, issue_risk, impact, status and submitted_at. Actor and timestamp live on the event. Report identity and the optional review UUID and reason are in the payload.
- Resubmission before is the last recorded submission content, even if a PM saved several edits. Correction before comes from the locked reviewed row. Review events link to immutable decisions and notes by review UUID. Without a prior recorded submission, before may be null. Versions begin with the first recorded R6 content. Never invent missing R5 values.
- The audit contains sensitive reporting text. Avoid credentials in reports, names, notes and reasons. Payloads exclude authentication secrets and document URLs. SQL does not redact arbitrary pasted text. Assess retention and storage as history grows.
- now() uses the transaction start for created_at, updated_at, submitted_at and reviewed_at where configured. Activity logs and the bootstrap marker use statement_timestamp(), the start of the statement, potentially before waiting for locks. Order report versions by version number even when timestamps coincide.

## Concurrency contract

1. All eight workflow RPCs and direct INSERT, UPDATE or DELETE on profiles, projects, weekly_periods, weekly_period_projects, weekly_updates, pmo_reviews, action_items, weekly_priorities and project_documents require READ COMMITTED. This includes administrative bootstrap, even for zero-row statements. Unsupported levels fail with SQLSTATE 25000. Reads remain available at other isolation levels. Client DML on logs is denied. The app cannot write snapshots or reviews directly.
2. The transaction advisory lock 78124019 is exclusive for profile writes and opening a period. All other guarded writes take it shared. Nested statements in the same transaction reuse it. This replaces the previous opening table lock. Project DML already takes a table lock before its statement trigger, so waiting for a conflicting table lock after obtaining the advisory lock could form a cycle.
3. After the gate, a VOLATILE function reads and locks the active actor FOR SHARE. A profile change must wait for active writers. Management locks its target FOR UPDATE and the profile guard checks the last Lead count and the target's open obligations. Bootstrap also uses 78124020 plus a unique singleton. Range validation keeps 74201931 plus GiST.
4. Open, close and scope addition lock the period FOR UPDATE. Addition then locks the project. Submit and review acquire FOR SHARE on the period before locking the report FOR UPDATE. Corrections lock the reviewed report. Closing checks outstanding rows under the period lock without requesting report row locks. A direct draft edit can already hold its report row before the row trigger obtains the shared period lock. The closing path does not wait on that report row.
5. Fresh statements inside VOLATILE functions at READ COMMITTED check current state after waits. REPEATABLE READ can retain a stale transaction snapshot. SERIALIZABLE would need a coordinated strategy for all writers and transaction retries. Neither is supported for these writes. R6 adds no coordination table.
6. Use one workflow per short client transaction. Combining a shared operation with a later exclusive request in competing transactions risks lock upgrades. Multiple rows in reverse order and manually held locks can also deadlock. Retry a deadlock victim's entire transaction after rollback and reauthorization. Monitor contention on profile changes and opening. The [validation report](validation-report.md) records the R6 two-session results and targeted R7 follow-up.

## Migration synchronization and risks

The [initial migration](../../supabase/migrations/20261229125525_init_pmo_tracker_schema.sql) keeps timestamp 20261229125525 under approved Strategy A. The R5 source SHA-256 was `ad96be2ecf0536e52c0d01d3bcdd16f6ddf2cb0ec71f65c99fbbef667d281d4e`. The owner reports that R5 was applied locally. Editing this file does not update that database. The source review did not inspect any hosted registry.

- Preserve the current local instance and dummy records. For later authorized runtime checks, use a separate empty disposable local Supabase instance with the reviewed R6 baseline. Check the actual catalog and apply tests there. Do not replay the entire initial file over R5 or mark its timestamp as synchronized manually.
- Before any synchronization, compare local history and installed definitions to source, assess data preservation and get approval for the chosen migration path. A populated R5 database needs a reviewed forward change or a separately authorized rebuild with a preservation plan.
- If R5 was applied in any shared or hosted environment, stop Strategy A, recover the historical file from a verified baseline and prepare a forward-only migration for separate approval. Do not infer a deployment from a filename.
- Authorization to edit source does not cover applying migrations, tests or deployment. Release checks include installed ACLs and JWT behavior, pgTAP, multi-session races, actual rollback, API representation and the PRD UAT gate. Actual execution results are recorded in the [validation report](validation-report.md).
