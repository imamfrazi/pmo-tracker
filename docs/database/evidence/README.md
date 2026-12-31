# Public database validation evidence

The Product Owner accepted G7 local technical sign-off for PMO Tracker Database Foundation R7. The project is in Phase 3 — Supabase Foundation. Hosted Development R7 and the one-time bootstrap are complete. See the [sanitized hosted acceptance summary](../validation-report.md#hosted-development-acceptance).

| Run | Actual result |
|---|---|
| R6 rehearsal and install | Rehearsal rollback and atomic installation verified |
| R6 pgTAP | 114/114 assertions across eight suites |
| R6 concurrency and JWT | 12/12 concurrency scenarios, 3/3 negative bootstrap checks, and 96 Data API/JWT checks passed |
| R7 rehearsal and populated upgrade | Expected catalog and privilege changes verified. Rehearsal rollback and post-commit data preservation verified. |
| R7 populated regression | 53/53 pgTAP assertions, 29/29 concurrency checks, and 63/63 Data API/JWT checks passed |
| R7 clean install | 167/167 assertions across ten suites, with rollback verified after each suite |

These counts describe individual runs. The clean run repeats assertion coverage from the isolated R6 and populated R7 runs. See the [validation report](../validation-report.md) for test coverage, findings, and remaining limitations.

| Migration | SHA-256 |
|---|---|
| Initial R6 | `3948cd3be2d3eff5cdd0679ace60f5ed948203594956f67cf90abdaebfaab0a9` |
| Incremental R7 | `2ea527081d7419a17808b6e7361843fcc1ff216da6827f9360f5308f2ae6c2e4` |

Authorized maintainers can request the **PMO-R7-G7-publication** archive through restricted project context. It preserves the original evidence index, detailed catalog, validation artifacts and the canonical PRD. The archive manifest SHA-256 is `6db1dea0483c73efac26f8060995d64098a7ef9298acfe0dc71e9cf5bc13d000`.
