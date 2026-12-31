# PMO Tracker database decisions — Revision 7

Phase 3 · Supabase Foundation. The [validation report](validation-report.md) records completed local R7 validation and Product Owner acceptance of G7. See the [Hosted Development acceptance](validation-report.md#hosted-development-acceptance) for the later hosted rollout and validation.

The canonical PMO Tracker PRD v1.1 Final in restricted project context, [R6 decisions](revision-6-decisions.md) and approved R7 decisions govern these changes. G5 reproduced writable project identity and timestamps, seven ordinary decisions without version references, and deadlocks in two directed batch patterns. Review Completion remains an open product decision.

## Payload permissions

The [incremental migration](../../supabase/migrations/20261230160349_protect_technical_columns_and_link_reviews.sql) narrows direct writes for the SQL role `authenticated`. RLS and the existing mutation guards still require an active Lead PMO. SELECT and existing RPC contracts are preserved.

| Object | R6 direct writes | R7 direct writes |
|---|---|---|
| projects | Table INSERT and UPDATE | Both operations allow project_code, project_name, client, segment, pm_id, ae_name, health, phase, jira_url, executive_summary_url |
| profiles | Table INSERT and two-column UPDATE | INSERT allows id, full_name, email, role, is_active. UPDATE allows full_name and email |

Clients omit project ID and both timestamps, including on edits and mixed business payloads. PostgreSQL supplies UUID and transaction time defaults. The existing update triggers set updated_at. Profile provisioning accepts the Auth UUID and initial access. Later access changes go through manage_profile_access. Supplying a prohibited column, even with a null or unchanged value, should fail the entire statement with 42501 before an audit event is created.

The migration checks effective INSERT and UPDATE for the five protected columns, including inherited grants and roles reachable via SET ROLE. Repeat these checks in regression. Treat owner and service_role as trusted platform principals. Keep them outside all application clients. Investigate unexpected ACLs before applying, with separate approval for any changes beyond these grants.

## Report version evidence

Use the weekly update UUID together with the version number. The report lock in each existing RPC serializes changes. Only the trusted workflows call the private, invoker-rights proof helper. It reads existing history under the caller's definer context and has no client EXECUTE grant.

| Event | Audit association |
|---|---|
| submitted, resubmitted | Existing report_v1.version identifies the new submission. Intermediate draft edits do not issue versions. |
| revision_required, reviewed | review_id → immutable pmo_reviews row. report_version → the submission under review. Both references belong to the same update. |
| corrected_reviewed_update | review_id → new immutable review. previous_report_version → source. Existing report_v1.version → result. Preserve reason, actor, before and after. |

For example, the PM submits v1 and the Lead requests revision on v1. The PM resubmits v2. The Lead approves v2, corrects v2 to v3 and then corrects v3 to v4. No timestamp sorting or rewriting of earlier events is involved.

The proof helper requires a unique consecutive sequence of positive numeric versions starting at one. It checks the latest event's format, scope, actor, source type, content and submitted_at instant against the locked row. For a submission, the version must equal one plus the count of revision decisions. This also rejects a missing resubmission with identical content and transaction time. For corrections the number of earlier decisions must match the source version. A source produced by a prior correction must also link to the corresponding review UUID and actor. Changing session time zone does not change the submission instant.

A missing, duplicate, inconsistent or unreadable source blocks the operation. The ordinary RPC checks before inserting a decision. The correction writer checks the locked pre-image during audit insertion. An exception aborts the entire RPC, including the update, review and token changes. Earlier records remain immutable. Audit readers must handle pre-R7 ordinary decisions with absent version fields. Treat these links as unknown. Investigate inconsistent legacy history separately and preserve its evidence.

## Supported transactions

- Use one short workflow per READ COMMITTED transaction. Keep user interaction and network requests outside the transaction. Higher isolation levels for guarded writes are rejected with 25000.
- Preserve the R6 order. Obtain the shared writer gate, or the exclusive gate for profile changes and opening, then revalidate and lock the actor. Submit and review lock the period FOR SHARE before the report FOR UPDATE. Opening and closing lock the period FOR UPDATE. Explicit inclusion then locks the project. Corrections hold the report row lock.
- Keep profile changes and opening separate from prior shared writes. Directed shared-to-exclusive upgrades and opposite project row orders produced 40P01 in G5. Avoid mixed batches. If several rows are essential, use a consistent ascending UUID order across writers.
- On 40P01 roll back the whole transaction. For replay-safe operations allow at most two retries after the initial attempt with increasing delay and jitter. Begin a new transaction, reauthorize, reread current state and recompute the action. Stop after the bound. Surface permission, validation and unsupported isolation errors immediately. Reconcile unknown commit outcomes against persisted data before considering another submission.

## Acceptance

Use the [R7 regression plan](revision-7-test-plan.md) for the two installation paths, approval boundaries, data preservation checks and runtime acceptance. An unchanged review RPC signature, a stable report_v1 contract, existing role boundaries and verified rollback are required for acceptance.
