# PMO Tracker database validation — G3 through R7

**Local R7 validation complete.** The populated upgrade and the clean installation both passed. The local results below preserve the Phase 3 database validation baseline. See [Hosted Development acceptance](#hosted-development-acceptance) for the subsequent hosted checks. The Product Owner accepted G7 local technical sign-off for R7 and the documented limits on version proof, history preservation and transaction patterns. The [public evidence summary](evidence/README.md) lists the results and the restricted archive reference for authorized maintainers.

## Actual results and scope

| Gate or run | Target | Actual result | Verification |
|---|---|---|---|
| G3 R6 rehearsal and install | Isolated local PostgreSQL 17.12 | Rehearsal and explicit rollback PASS. Separate atomic install PASS. | Pre-/post-rollback fingerprints identical. Final catalog matched the rehearsal. Application fixture tables were empty. |
| G4 R6 pgTAP 001–008 | Isolated R6 | 8 suites, **114 PASS, 0 FAIL, 0 SKIP, 0 NOT RUN** | pgTAP 1.3.3, separate sessions and rollback 8/8. Application and checked Auth tables remained empty. |
| G5 concurrency and bootstrap | Isolated populated R6 | **12/12** concurrency scenarios, **3/3** negative bootstrap, **33** recorded blocking observations | Both bootstrap branches observed with one durable marker. Unsupported isolation rejected with `25000`. Snapshot, assignment, lifecycle, history and access invariants checked. |
| G5 genuine JWT | Isolated R6, Auth → Kong → PostgREST | **96 PASS** from 3 earlier HTTP controls and 93 final-run checks | Lead, both PMs, Viewer, inactive and anonymous paths. Snapshot and reassignment visibility, column restrictions, RPCs, escalation, audit and closed writes. |
| G5 supplemental | Isolated R6 | Technical-column probe **FAIL**. Review traceability gap and directed deadlocks observed. | Lead SQL could supply project ID and both timestamps on INSERT and change ID and created_at on UPDATE. Probe rolled back. Seven ordinary review events lacked a version. Both directed cycles selected a `40P01` victim and rolled back. |
| R7 rehearsal | Isolated populated R6 | **PASS**, explicit ROLLBACK | Catalog, data fingerprints, ACL and fixture state matched baseline after rollback. Read-only proof passed for five submitted/reviewed rows. |
| R7 populated upgrade | Same isolated local environment | **PASS**, atomic COMMIT and separate post-commit verification | Expected ACL/function changes matched rehearsal. Existing rows, immutable history and Auth state matched pre-apply fingerprints. |
| R7 populated pgTAP 009–010 | Upgraded R7 | **53 PASS, 0 FAIL, 0 SKIP, 0 NOT RUN** | Exit 0 and verified rollback for both. Reused a verified synthetic Lead from the existing bootstrap inventory. |
| R7 targeted concurrency | Upgraded R7 | **29/29 recorded checks PASS** | CON-06–09 regressions, review waiting for commit and rollback of resubmission, no-op correction, consecutive version pairs, directed deadlock and full rollback. Used a new legacy-shaped review fixture. |
| R7 targeted JWT | Upgraded R7 | **63/63 recorded checks PASS** | Genuine per-user JWTs, valid provisioning and portfolio writes, technical column rejection before and after snapshot reference, role restrictions, unchanged row and audit fingerprints on negative writes, and closure of five login accounts. |
| R7 clean install | Disposable PostgreSQL 17.12 | Ordered installation PASS. **167 PASS, 0 FAIL, 0 SKIP, 0 NOT RUN** across 10 suites. | Dedicated pinned PostgreSQL and GoTrue, no published ports. Catalog matched upgraded R7. Separate sessions, verified rollback 10/10, clean application and checked Auth tables. |

These totals describe executions and observations. The clean run repeats the 114 R6 assertions and 53 R7 assertions on a different installation path. G5 scenario counts, blocking observations, JWT controls and R7 targeted checks use different units and share coverage. They are not summed into a unique test-case total.

## Test breakdown

| Suite | Purpose | G4 R6 | R7 populated | R7 clean |
|---|---|---:|---:|---:|
| 001 | Security privileges and unsupported isolation | 14 | — | 14 |
| 002 | Profiles, assignments and last-Lead rules | 14 | — | 14 |
| 003 | Period range, snapshot scope and lifecycle | 17 | — | 17 |
| 004 | Weekly reporting and reassignment visibility | 13 | — | 13 |
| 005 | Review, correction token and immutable decisions | 20 | — | 20 |
| 006 | Audit actor, event coverage and atomic failure | 15 | — | 15 |
| 007 | Referential integrity and historical retention | 11 | — | 11 |
| 008 | Trusted bootstrap provenance | 10 | — | 10 |
| 009 | Effective ACLs and technical columns | — | 28 | 28 |
| 010 | Version linkage, fail-closed review and correction | — | 25 | 25 |

Numbers are passing assertions. Dashes indicate suites outside that run's scope. Executed suites had no unexpected TAP diagnostics, skips, TODOs, bailouts or errors. Negative cases checked the expected SQLSTATE. One suite can contain several assertions against one behavior.

## Integrity and findings

- **Migration SHA-256.** R6 `3948cd3be2d3eff5cdd0679ace60f5ed948203594956f67cf90abdaebfaab0a9`. R7 `2ea527081d7419a17808b6e7361843fcc1ff216da6827f9360f5308f2ae6c2e4`.
- **R7 catalog equivalence.** 12 tables, 39 total indexes including 19 explicit, 50 constraints, 40 triggers, 18 RLS policies and 33 functions including 21 definers. Effective grants, role membership, owner, search paths, function execution and helper isolation matched across clean and populated paths.
- **R7 provenance.** Read-only rehearsal inspected 11 version events across eight reports. No inspected sequence, scope, correction-link or before-image issue was found. Seven old ordinary decisions lack a version and three old corrections lack the prior version field. R7 records the new links and rejects unprovable current evidence. Existing records were not backfilled. The online proof does not validate every historical link's content.
- **Fixture preservation.** Fingerprints confirmed preservation of existing rows and immutable history before and after synthetic fixture creation. API login fixtures were disabled, logged out and blocked. SQL-only identities had no password. Final checks found zero sessions, zero unrevoked refresh tokens and zero correction tokens. The clean run left empty application and Auth fixture tables, with both clean containers stopped and the clean volume retained.
- **Environment boundary.** R5 and the isolated upgraded R7 Docker metadata matched their established baselines after clean validation. No R5 database or Hosted Development access was used. Source migration and suite hashes matched their approved versions.

## Runner adjustments and audit trail

| Stage | Adjustment and reason |
|---|---|
| G3/G4 resource gating | Workstation memory pressure initially blocked work. Retries began only after Normal memory pressure was reverified. SQL execution used target-guarded `psql` with `ON_ERROR_STOP`; rehearsal proof required rollback and an independent baseline comparison. |
| G5 bootstrap and concurrency | The first temporary runner lost SQLSTATE after an expected error left a transaction aborted. A `psql` status marker outside SQL captured the error and subsequent rollback. A CON-06 matcher expected different wording; the actual `P0001` and unchanged draft and audit confirmed the right guard. |
| G5 HTTP and approval | A local Python module name was shadowed by the HTTP function. After that correction, one scoped execution request was rejected by the automated reviewer. A later approved invocation reached the isolated API. GoTrue's local signup response used numeric 422; the runner verified the disabled-signup message and no persisted signup. |
| R7 rehearsal, apply and integration | The repository guard was adapted in memory to permit exactly six hash-pinned R7 source additions while retaining 101 prior hashes. The disk wrapper stayed unchanged. The post-upgrade runner switched its comparison from the R6 catalog to the verified R7 catalog. Existing test assertions stayed unchanged. |
| R7 clean startup | The runner distinguished Docker metadata before and after startup and verified the selected network and mount before applying migrations. The catalog reader was corrected for SQL NULL rows and the Auth section's result index. These retries reused the same disposable resources before app migrations and pgTAP. |

## Hosted Development acceptance

| Gate | Result |
|---|---|
| H1–H2 | Dedicated worktree prepared and approved Hosted Development target verified. |
| H2-R | Encrypted logical backup and scoped restore verified. Ownership and all six applicable default ACL entries matched after normalizing the disposable platform defaults. |
| H3 | R6 and R7 applied in order. The registry contains both approved versions. |
| H4 | Read-only comparison matched the approved schema, 50 constraints, 39 indexes, 40 triggers, 18 RLS policies, and 33 functions including 21 definers. Effective application privileges matched the client role baseline. All 14 anonymous API checks matched expectations, including denial for the private schema. |
| H5-A–H5-C | Bootstrap prerequisites verified, one confirmed Auth user provisioned, and one active Initial Lead PMO profile committed with its immutable marker. Post-commit inspection confirmed public signup disabled, zero Auth sessions, and an unchanged security catalog and migration registry. Product Owner accepted H5-C. |
| H6-A–H6-B | Public-schema types generated through the read-only Management API. Ten tables, 88 columns, 17 public-schema foreign keys including two composite keys, and nine public RPCs matched H4. The Auth relation is outside the generated schema. Typed client integration, lint, typecheck, and build were accepted. |

Phase 3 technical implementation is complete. Final Git integration and Phase 3 sign-off are pending H7-B. Phase 4 has not started. Keep detailed operational artifacts outside the public repository.

### Residual risk and validation boundaries

- R7 verifies that the current report matches its latest evidence. Online proof leaves the contents of earlier historical links unverified. Existing audit and review records remain immutable.
- Directed lock-order inversions can produce `40P01`. Use short `READ COMMITTED` transactions in the documented lock order. Bound retries to replay-safe operations after full rollback, reauthorization, and a fresh state read. Reconcile uncertain commits before retrying.
- Hosted `service_role` default ACLs differ from the local platform. Hosted catalog inspection found narrower application DML and function execution access for this administrative role. The hosted defaults retain operational rights on public application tables and belong within the server-side trust boundary.
- The Free Plan recovery baseline had no physical backups and PITR disabled. The accepted logical restore covers the tested database inventory, ownership, and ACLs. Full platform configuration recovery, including Storage, external integrations, and secret dependencies, remains untested.
- The bootstrap marker records the database session role and change reference. Independent attribution of the individual approving or performing the change depends on administrative audit evidence.
- Generated types describe shape, nullability, defaults, relationships, and RPC signatures. Database RLS, column privileges, `CHECK` constraints, and workflow guards enforce access and business rules.
- Genuine-JWT workflow results above are local. Authenticated hosted workflows, login end-to-end, and frontend RBAC remain for a separately authorized next phase. Production deployment has separate approval.
- The Review Completion denominator remains an open product decision.
