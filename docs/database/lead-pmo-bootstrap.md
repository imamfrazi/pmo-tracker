# One-time initial Lead PMO bootstrap

This procedure provisions the first active `lead_pmo` profile after the approved schema migration is installed. It is an administrative operation, not an application signup flow or RPC. Never put a service-role key in the frontend.

## Preconditions

1. An authorized administrator has invited or otherwise provisioned the intended user in Supabase Auth. Public self-registration must not be used for this bootstrap.
2. Obtain the exact Auth user UUID, full name, and email from the trusted administrative workflow.
3. Confirm there is no active Lead PMO profile and no existing row in `private.initial_lead_bootstrap_log`. The database trigger also enforces both checks. A previous bootstrap log permanently closes this path, even if that Lead PMO profile has since been removed or deactivated.
4. In the Supabase SQL Editor, first inspect `session_user` and `current_user`. Continue only if `session_user` is `postgres`; otherwise stop and have the database administrator adapt the procedure. Do not bypass the trigger or RLS.
5. Create or identify the approved change/ticket reference. Keep the corresponding operator identity and execution timestamp in the Supabase administrative audit record. The transaction-local custom setting below is a required correlation value, not proof of operator identity or authorization.

## One-time SQL Editor operation

Run this only as the trusted database administrator, after confirming the preconditions. Replace every placeholder. The local bootstrap path was validated with synthetic fixtures. The Hosted Development bootstrap was completed and accepted. Apply this procedure only to a fresh target with separate authorization. See the [validation report](validation-report.md).

```sql
BEGIN;

SET LOCAL pmo.bootstrap_change_reference = 'CHANGE-REFERENCE';

INSERT INTO public.profiles (id, full_name, email, role, is_active)
VALUES (
    'AUTH-USER-UUID',
    'Lead PMO Name',
    'lead.pmo@example.invalid',
    'lead_pmo',
    TRUE
);

COMMIT;
```

The profile trigger permits the unauthenticated database session only when `session_user = 'postgres'`, the inserted row is an active `lead_pmo`, no bootstrap log exists, that insert creates exactly one active Lead PMO, and a non-empty transaction-local change reference is present. The trigger takes a dedicated transaction-level advisory lock before checking the active Lead count and bootstrap log. Concurrent attempts serialize on that lock: after the first transaction commits, the next attempt sees the durable log and is rejected. If the first transaction rolls back, its profile and log both roll back, so a later valid attempt can proceed.

The profile insert and provenance log insert run in the same transaction. A unique singleton index on the private log is an additional database-level guard against more than one successful marker. Triggers reject UPDATE, DELETE, and TRUNCATE of the log. It is not exposed through the application API; `PUBLIC`, `anon`, and `authenticated` have no table privileges. A later attempt is rejected based on the log even if the original Lead PMO profile is no longer present. Do not delete or edit bootstrap provenance.

Because no authenticated PMO actor exists yet, this administrative bootstrap is deliberately not attributed to the new profile in `public.activity_logs`. The private bootstrap row records the database session user, profile UUID, reference, and timestamp, but the custom GUC and database session user do not establish which human operator initiated the operation. Verify the operator identity through the Supabase administrative audit record and link it to the approved change/ticket reference. Normal profile provisioning after bootstrap uses the authenticated Lead PMO's `auth.uid()` and creates a `profile_created` activity event.

## Verify

As the trusted administrator, verify that the intended profile is the only active Lead PMO and that the private bootstrap record matches the change reference and Auth UUID. Preserve the project audit record with the operator identity. Do not rerun the insert if any verification is unclear; stop and investigate first.
