-- R6 / security_privileges. Disposable, empty R6 database only. Run as postgres with pgTAP installed.
\set ON_ERROR_STOP on
-- No fixtures needed. Verify both entry points reject before touching rows.
BEGIN ISOLATION LEVEL REPEATABLE READ;
DO $$
BEGIN
    BEGIN
        UPDATE public.projects SET health='green' WHERE FALSE;
        RAISE EXCEPTION 'direct mutation guard missing';
    EXCEPTION WHEN SQLSTATE '25000' THEN
        IF SQLERRM <> 'PMO mutations require READ COMMITTED' THEN RAISE; END IF;
    END;
    BEGIN
        PERFORM public.close_weekly_period(gen_random_uuid());
        RAISE EXCEPTION 'RPC isolation guard missing';
    EXCEPTION WHEN SQLSTATE '25000' THEN
        IF SQLERRM <> 'PMO mutations require READ COMMITTED' THEN RAISE; END IF;
    END;
END $$;
ROLLBACK;
-- No fixtures needed. Verify both entry points reject before touching rows.
BEGIN ISOLATION LEVEL SERIALIZABLE;
DO $$
BEGIN
    BEGIN
        UPDATE public.projects SET health='green' WHERE FALSE;
        RAISE EXCEPTION 'direct mutation guard missing';
    EXCEPTION WHEN SQLSTATE '25000' THEN
        IF SQLERRM <> 'PMO mutations require READ COMMITTED' THEN RAISE; END IF;
    END;
    BEGIN
        PERFORM public.close_weekly_period(gen_random_uuid());
        RAISE EXCEPTION 'RPC isolation guard missing';
    EXCEPTION WHEN SQLSTATE '25000' THEN
        IF SQLERRM <> 'PMO mutations require READ COMMITTED' THEN RAISE; END IF;
    END;
END $$;
ROLLBACK;
BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL search_path = public, extensions, pg_catalog;
DO $$
DECLARE k TEXT; v_id UUID;
BEGIN
    -- Never adapt an existing account or remove an earlier bootstrap marker.
    IF session_user <> 'postgres' OR current_user <> 'postgres' OR auth.uid() IS NOT NULL
       OR EXISTS (SELECT FROM public.profiles) OR EXISTS (SELECT FROM private.initial_lead_bootstrap_log)
       OR EXISTS (SELECT FROM private.review_correction_tokens) THEN
        RAISE EXCEPTION 'requires clean disposable R6 instance, postgres session, no PMO profiles or bootstrap';
    END IF;
    FOREACH k IN ARRAY ARRAY['lead','pm','other','viewer','inactive'] LOOP
        v_id := gen_random_uuid();
        PERFORM set_config('fixture.' || k,v_id::TEXT,TRUE);
        INSERT INTO auth.users(id,email) VALUES (v_id,v_id::TEXT || '@example.invalid');
    END LOOP;
END $$;
CREATE FUNCTION pg_temp.f(k TEXT) RETURNS UUID LANGUAGE sql STABLE AS
$$ SELECT current_setting('fixture.' || k)::UUID $$;
SELECT plan(14);
SET LOCAL pmo.bootstrap_change_reference = 'R6-isolated-fixture';
INSERT INTO public.profiles(id,full_name,email,role)
SELECT id,'Test Lead',email,'lead_pmo' FROM auth.users WHERE id = pg_temp.f('lead');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('lead')::TEXT,TRUE); END $$;
INSERT INTO public.profiles(id,full_name,email,role,is_active)
SELECT pg_temp.f(k),k,pg_temp.f(k)::TEXT || '@example.invalid',
       CASE WHEN k IN ('pm','other') THEN 'pm' ELSE 'viewer' END, k <> 'inactive'
FROM unnest(ARRAY['pm','other','viewer','inactive']) AS t(k);

SELECT ok(NOT has_table_privilege('anon','public.projects','SELECT'), 'anon has no portfolio SELECT');
SELECT ok(NOT has_table_privilege('authenticated','public.weekly_periods','INSERT'), 'no table INSERT');
SELECT is((SELECT array_agg(attname::TEXT ORDER BY attname) FROM pg_attribute
 WHERE attrelid='public.weekly_periods'::regclass AND attnum>0 AND NOT attisdropped
 AND has_column_privilege('authenticated',attrelid,attname,'INSERT')),
 ARRAY['end_date','period_name','start_date','submission_deadline','week_number'], 'only five writable period columns');
SELECT ok(NOT EXISTS (
 SELECT FROM pg_proc p CROSS JOIN (VALUES ('anon'),('authenticated')) AS r(role_name)
 WHERE p.pronamespace='private'::regnamespace AND p.proname IN
 ('lock_mutation','guard_mutation_statement','audit_business_change','record_report_version',
  'prevent_history_truncate','consume_review_correction_token','prevent_initial_lead_bootstrap_log_mutation')
 AND has_function_privilege(r.role_name,p.oid,'EXECUTE')), 'internal functions deny API execution');
INSERT INTO public.projects(project_code,project_name,client,segment,pm_id,health,phase)
VALUES ('P1','Alpha','Test','B2B',pg_temp.f('pm'),'green','development');
DO $$ BEGIN PERFORM set_config('fixture.project',(SELECT id::TEXT FROM public.projects WHERE project_code='P1'),TRUE); END $$;

SET LOCAL ROLE anon;
SELECT throws_ok($q$SELECT * FROM public.projects$q$,'42501',NULL,'anonymous denied');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('inactive')::TEXT,TRUE); END $$;
SELECT is((SELECT count(*) FROM public.projects),0::BIGINT,'inactive sees no projects');
SELECT throws_ok($q$SELECT public.get_reporting_project_metadata(gen_random_uuid())$q$,'42501',NULL,'inactive RPC denied');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('viewer')::TEXT,TRUE); END $$;
SELECT throws_ok($q$UPDATE public.projects SET health='red'$q$,'42501',NULL,'viewer cannot write');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('pm')::TEXT,TRUE); END $$;
SELECT throws_ok($q$UPDATE public.profiles SET role='lead_pmo' WHERE id=auth.uid()$q$,'42501',NULL,'no escalation via table');
SELECT throws_ok($q$SELECT public.manage_profile_access(auth.uid(),'lead_pmo',TRUE)$q$,'42501',NULL,'no escalation via RPC');
SELECT throws_ok($q$UPDATE public.projects SET health='red'$q$,'42501',NULL,'PM cannot change health');
SELECT throws_ok($q$SELECT private.consume_review_correction_token(gen_random_uuid())$q$,'42501',NULL,'no direct token consumption');
SELECT throws_ok($q$INSERT INTO public.activity_logs(actor_id) VALUES (auth.uid())$q$,'42501',NULL,'no client audit insert');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('lead')::TEXT,TRUE); END $$;
UPDATE public.projects SET health='yellow' WHERE project_code='P1';
SELECT is((SELECT health FROM public.projects WHERE project_code='P1'),'yellow','Lead can change health');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
