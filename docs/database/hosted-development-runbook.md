# PMO Tracker — Hosted Development migration runbook

**Hosted Development is on R7.** H3 applied the two approved migrations, H4 passed read-only validation, H5 completed the one-time Initial Lead PMO bootstrap, and H6 integrated the generated public types. See the [Hosted Development acceptance](validation-report.md#hosted-development-acceptance) for the sanitized record. Use the procedure below only for a separately authorized target or change window.

## 1. Pre-deployment verification

1. Confirm the target project and its exact Development project ref in the Supabase Dashboard and the approved change record. Check that the operator has the intended organization/project access and an approved administrative database connection with certificate and hostname verification. Keep connection details and credentials in approved secret storage.
2. Work from a reviewed checkout. Confirm the migration directory contains the approved files and no staged bundle changes. Compare hashes with the following manifest.

   | Order | File | SHA-256 |
   |---:|---|---|
   | 1 | [20261229125525_init_pmo_tracker_schema.sql](../../supabase/migrations/20261229125525_init_pmo_tracker_schema.sql) | `3948cd3be2d3eff5cdd0679ace60f5ed948203594956f67cf90abdaebfaab0a9` |
   | 2 | [20261230160349_protect_technical_columns_and_link_reviews.sql](../../supabase/migrations/20261230160349_protect_technical_columns_and_link_reviews.sql) | `2ea527081d7419a17808b6e7361843fcc1ff216da6827f9360f5308f2ae6c2e4` |

   ```bash
   shasum -a 256 supabase/migrations/20261229125525_init_pmo_tracker_schema.sql \
     supabase/migrations/20261230160349_protect_technical_columns_and_link_reviews.sql
   ```

3. With read-only target access, capture server version, database/session identity, schemas, extensions, roles and membership options, effective/default ACLs and migration history. Compare against the locally validated PostgreSQL 17.12 platform. Confirm compatible PostgreSQL 17, `auth.users(id UUID)`, `auth.uid()`, UUID defaults, daterange GiST exclusion support and expected Auth/API roles. Verify that the trusted migration role can reference Auth, create the application objects and retain the intended owners. Hosted Supabase provisions platform objects. The local platform hook, seed credentials and pgTAP installation are excluded from release SQL.
4. Require an empty PMO application catalog for the first install. If a migration is already registered, compare its actual installed objects and provenance. Stop for any unknown history row, manually installed schema, conflicting object, older incompatible server, or unexpected privilege. Have the database owner agree a reconciliation plan before executing.
5. Confirm the available backup or point-in-time recovery policy for this project's plan, the recovery point and the tested restore procedure. Record baseline row counts and existing immutable-data fingerprints if any application objects already exist. Arrange a maintenance window with application writes paused. [Supabase backup guidance](https://supabase.com/docs/guides/platform/backups)

## 2. Apply only the approved migration order

Use the Supabase CLI version approved for the window. Examples below follow CLI v3 targeting. Check the installed help and the resolved target printed by the CLI before proceeding. The variable contains only the verified Development project ref.

```bash
supabase --version
supabase migration list --remote="$DEVELOPMENT_PROJECT_REF"
supabase db push --dry-run --skip-vault --remote="$DEVELOPMENT_PROJECT_REF"
```

Use the dry run only with a verified connection path that avoids temporary remote login roles or other remote writes. H3 used an explicit password-free Session Pooler URL with TLS `verify-full` and an approved temporary `PGPASSFILE`. On a fresh target the dry run must list exactly the two approved timestamps, R6 then R7. Check the CLI's transaction behavior for that version and use the deployment change record to authorize the execution. The full clean validation used one atomic transaction for the ordered pair. A CLI deployment can record success per migration, so its operator must handle a partial success between R6 and R7.

```bash
supabase db push --skip-vault --remote="$DEVELOPMENT_PROJECT_REF"
supabase migration list --remote="$DEVELOPMENT_PROJECT_REF"
```

Keep the confirmation prompt and review it before accepting. Exclude seed data, custom roles, and Vault changes. Verify that both migration versions were recorded. For any separately authorized manual execution path, document the exact file hashes, transaction boundaries and catalog evidence, and reconcile the version registry through the approved operational process. Registration is distinct from executing DDL. [Supabase deployment migrations](https://supabase.com/docs/guides/deployment/database-migrations) · [CLI v3 targeting](https://supabase.com/docs/guides/local-development/cli/migrating-to-v3)

## 3. Verify before enabling writes

- Use a separate read-only session. Compare the application object inventory against the validated R7 catalog by definition and role name. Obtain the catalog through the [maintainer evidence reference](evidence/README.md). Platform-specific IDs and unrelated extensions can differ. Check 10 public and two private tables, 50 constraints including both composite FKs and the GiST exclusion, 19 explicit indexes and 39 including constraint-backed indexes, 40 triggers, 18 RLS policies and 33 functions including 21 definers.
- Check ownership, `search_path`, function EXECUTE, RLS on all public tables, effective column ACLs and role inheritance or `SET ROLE`. Verify no application write contract includes project IDs or generated timestamps. Verify hardening on profile provisioning and the internal version proof helper. Keep the `private` schema out of the exposed API schemas and document any administrative `service_role` default differences.
- Confirm expected initial rows and absence of fixtures on a fresh target. With separate approval for smoke data, use minimal synthetic accounts and verify genuine-JWT read/write scope, denied technical writes with no persisted or audit change, and explicit review version fields. Preserve immutable history and close fixture access according to the approved smoke plan.
- Record sanitized evidence with migration timestamps, hashes, effective catalog differences, operator and change record. Verify state and approval before opening traffic.

## 4. Trusted first Lead PMO

The Hosted Development bootstrap is complete and its marker was verified after commit. For a fresh approved environment, use the [one-time bootstrap procedure](lead-pmo-bootstrap.md) only after the migration and security checks pass and the provisioning action has been authorized. Provision the intended person in Supabase Auth through the approved admin workflow. Confirm no active Lead and no existing marker. Use the approved database session with `session_user = 'postgres'`, no Auth JWT and a nonblank change reference. Insert the Auth UUID, name, email and initial Lead access in a single transaction. Verify the private singleton marker, matching UUID and audit reference. Preserve the operator's administrative audit entry. Subsequent provisioning is handled by the authenticated Lead. Never delete a marker to retry bootstrap.

## 5. Generate database types

The accepted Hosted Development types are in `src/lib/supabase/database.types.ts`, and the client uses `createClient<Database>()`. After a separately approved schema change and catalog comparison, regenerate public TypeScript definitions through the verified Development ref. Write to a temporary reviewed output and compare it before introducing a repository types artifact. Public CLI schema types describe shape, not RLS or the client write allowlists. Continue using explicit allowed payloads for writes.

```bash
supabase gen types --lang typescript --remote="$DEVELOPMENT_PROJECT_REF" --schema public > "$TYPES_OUTPUT"
```

Set `TYPES_OUTPUT` to an approved writable path. Confirm the generated types include expected tables and RPC signatures, with no private schema. Validate the generated file before adoption, then run lint, the TypeScript build check, and the local frontend build. [Supabase CLI v3 type generation](https://supabase.com/docs/guides/local-development/cli/migrating-to-v3) · [CLI gen types reference](https://supabase.com/docs/reference/cli/supabase-gen-types)

## 6. Failure and recovery

- If validation fails before an enclosing transaction commits, roll it back. Use a fresh connection to verify catalog, ACL, data fingerprints and migration state. For a lost connection or uncertain COMMIT, reconcile persisted state before retrying.
- If a CLI attempt leaves R6 applied and R7 unapplied, keep traffic closed and capture the observed timestamps, exact definitions and data. Determine whether a scoped R7 retry or reviewed forward repair is appropriate, then obtain approval for the selected action.
- If a defect is found after COMMIT, quarantine writes and preserve audit and fixture evidence. Prefer a reviewed forward correction where feasible. Any restore or PITR operation requires approval for the recovery point, expected data loss and blast radius. Preserve the original migration files. A registry edit, reset or blind reapply is not a rollback.
- After approved recovery, compare migration history, catalog and original data, confirm the bootstrap marker, and repeat authorized smoke checks before reopening traffic.
