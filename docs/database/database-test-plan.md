# PMO Tracker database regression plan

Historical R6 regression plan and rerun procedure. The [validation report](validation-report.md) records 114/114 R6 assertions, 12/12 concurrency scenarios, the G5 findings and R7 follow-up. The [R6 decisions](revision-6-decisions.md) describe the expected behavior at the time. Source approval does not authorize future database execution.

## Environment and fixtures

Use a separate, empty disposable local Supabase instance with PostgreSQL 17, the reviewed R6 source, Supabase Auth objects, anon/authenticated roles and pgTAP available in extensions or public. Verify project, database endpoint, migration content, version and effective grants first. The owner's local R5 database and hosted databases are out of scope. A timestamp alone cannot identify R6.

After separate runtime approval, use the [Supabase CLI database test runner](https://supabase.com/docs/reference/cli/supabase-test-db) with local targeting and the files under [supabase/tests/database](../../supabase/tests/database). Run one file at a time against an idle disposable instance. Require a complete TAP plan with all assertions successful, no diagnostics or setup errors and no unexpected SQLSTATE. Record CLI, PostgreSQL and pgTAP versions, migration SHA-256 and failing assertion details. Do not print tokens or report text in shared logs.

Each suite starts as postgres without a JWT. The fixture block aborts if a PMO profile, bootstrap marker or token exists. Bootstrap and last-Lead cases require a pristine PMO schema. Create fresh random Auth IDs, use the real bootstrap and provisioning paths, then change SQL role and transaction-local caller identity. Verify the last Lead fixture has exactly one active Lead. No account lookup uses an existing dummy UUID. No existing rows are cleared for test preparation.

Run on a clean instance even though each file rolls back. Identity sequences can advance despite rollback. Suite 006 installs a transaction-local fault trigger and suites 006–008 attempt protected operations inside negative assertions. Suite 001 also uses two small independent transactions for isolation assertions with no target rows. On unexpected errors stop and discard the disposable instance. Never empty an existing database to satisfy a precondition.

## Single-session matrix

| Source file | Assertions and evidence | G4 result |
|---|---|---|
| 001_security_privileges.test.sql | Table and column ACLs, internal EXECUTE, anonymous, inactive, viewer, PM escalation, direct audit write, Lead health. Separate negative checks require 25000 and the isolation message for direct DML and RPC under both unsupported levels. | 14/14 PASS |
| 002_profiles_projects.test.sql | Sole Lead, active assignment, reassignment, open required missing/draft/submitted/revision obligations, reviewed exception, actor and inactive PM rejection | 14/14 PASS |
| 003_weekly_periods.test.sql | Five-column insert, protected status/creator, inclusive overlap, short adjacent period, dependencies, lifecycle, blocked closing, draft and missing preservation, closed writes | 17/17 PASS |
| 004_weekly_reporting.test.sql | Actual INSERT RETURNING id, row visibility, duplicate, whitespace, immutable snapshot ownership, restricted metadata, current portfolio boundaries | 13/13 PASS |
| 005_review_correction.test.sql | Repeated editing, exact version values, actor and reason, rejection without side effects, token mismatch and replay, immutable review history | 20/20 PASS |
| 006_audit_integrity.test.sql | Exact event counts, snapshot UUID, attribution, action deltas, URL omission, append-only protections and rollback on injected audit failure | 15/15 PASS |
| 007_referential_integrity.test.sql | Validated triple FK, behavioral action-update pair, parent retention, snapshot and history immutability | 11/11 PASS |
| 008_bootstrap.test.sql | Empty marker and Lead count, blank reference rejection, atomic provenance, second attempt and deletion protection | 10/10 PASS |

Check privileges as API roles. A filtered UPDATE can succeed with no changed rows. Verify persisted values from an authorized context. Distinguish 42501, P0001 with the expected message, 23503, 23505, 25000 and 23P01. The date guard can raise P0001 before the GiST constraint. A permissions failure alone is insufficient evidence of a working business constraint.

## Multi-session protocol

These cases require independent sessions and cannot be proved by single-session TAP. Use a fresh disposable fixture for each ordering. For CON-01 start with two generated Auth users and no profiles. For the rest use committed generated profiles for Leads L1 and L2, PM A and PM B, projects X and Y and required period W as specified. Use the same setup logic as suites 002–005 in a dedicated fixture transaction. Never share uncommitted fixtures between sessions. Store fixture IDs separately per session. Do not use the application database or pre-existing identities.

1. Start sessions A and B at READ COMMITTED unless specified. Set each caller to authenticated and supply the fixture JWT subject locally, except administrative bootstrap. Confirm the expected actor before each operation.
2. Execute A's operation and keep its transaction open. Start B's competing operation. Observe any wait from a third privileged test session using pg_blocking_pids. Capture blockers and a bounded timeout. A timeout, unexpected deadlock or session error is not a successful assertion.
3. Commit A if successful, otherwise roll back A. Let B finish and commit only successful operations. After a rejection roll back B. Check final committed state from a fresh observer snapshot. Repeat with reversed order and with A rolled back where relevant.
4. Record actual status, SQLSTATE, final counts, actor IDs and event version ordering against each expectation. Never use the script exit code as the only evidence.

| ID | Session A | Session B | Expected wait and committed assertion |
|---|---|---|---|
| CON-01 | Bootstrap Lead 1 | Bootstrap Lead 2 | B waits on writer coordination. One committed profile and marker with matching ID. On rollback of A, B can bootstrap. |
| CON-02 | L1 demotes L2 | L2 demotes L1 | B waits then fails actor validation. One active Lead remains. Repeat using self-deactivation by each Lead to exercise last-count check. |
| CON-03 | Assign X to previously free B | Deactivate B | B session waits. Assignment first blocks deactivation. Deactivation first blocks assignment. Zero active projects with inactive/non-PM assignee. |
| CON-04 | Open draft W | Reassign X from A to B | Competing writer waits. Exactly one snapshot for X with the PM at opening. Repeat with phase change, project creation and explicit scope addition. |
| CON-05 | Insert a flexible date range | Insert another sharing one boundary day | Date lock serializes. One succeeds, one overlap error. Adjacent non-overlap control gives two rows. |
| CON-06 | PM submits draft in W | Lead closes W | Closing waits then rejects outstanding work. Closing first leaves draft unchanged and blocks submit. Repeat with draft edit and draft insert. |
| CON-07 | Lead requests revision of submitted report | Lead closes W | Closing waits then rejects revision. Closing first already fails on submitted. Repeat with reviewed decision where closing may succeed after commit. |
| CON-08 | Correct Reviewed to version A | Correct same report to different version B | B waits on update. Exactly two new versions, second before matches first report values, two reviews and no tokens. Identical second correction must fail. |
| CON-09 | L1 revokes L2 access | L2 attempts project edit or period RPC | Writer waits then fails reauthorization. No edit or event from revoked actor. Reverse order allows already authorized write to finish first. |
| CON-10 | Resolve reassigned PM's last submitted obligation by review | Deactivate PM | Deactivation waits then succeeds only for reviewed with no active assignments. Repeat with revision, missing report and scope addition. |
| CON-11 | REPEATABLE READ direct update | READ COMMITTED authorized update | A rejects with 25000 before mutation, B unaffected. Check no event for A. |
| CON-12 | SERIALIZABLE management RPC | READ COMMITTED management RPC | A rejects with 25000 before mutation. Only the valid B access event remains. |

## API and release checks

- Confirm actual owner, search_path, function EXECUTE, private schema exclusion and table/column grants from PostgreSQL catalogs and API config. Exercise real anonymous, active, inactive and authenticated requests. Simulated subjects in pgTAP do not verify JWT transport.
- Request the inserted row via the Data API and check the draft contents and snapshot scope. Repeat with an unauthorized PM. Record the outcome without assuming an R5 reproduction.
- Verify former assignee reporting metadata contains exactly six fields, current master remains inaccessible, and current action items and documents are filtered. Verify the viewer can read reporting without writing.
- Check the difference between compliance and completion with a mixture of submitted, revision_required, reviewed, draft and missing reports. No metric calculation is added by R6.
- Verify rollback under a rejected audit insert from both direct DML and a workflow RPC. Check no partial status, history, token or marker remains. Check both caller and audit actor IDs.
- Review contention during profile changes and period opening. Exercise competing shared-to-exclusive lock upgrades and reverse-order batches separately. An aborted transaction must leave no partial changes. Record retries and investigate any deadlock in the supported single-workflow ordering.
- Require Product Owner review of runtime results and the separate synchronization plan before any hosted deployment.
