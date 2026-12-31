-- R6 / bootstrap. Disposable, empty R6 database only. Run as postgres with pgTAP installed.
\set ON_ERROR_STOP on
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
SELECT plan(10);

SELECT is((SELECT count(*) FROM public.profiles WHERE role='lead_pmo' AND is_active),0::BIGINT,'no Lead exists');
SELECT is_empty($q$SELECT id FROM private.initial_lead_bootstrap_log$q$,'marker absent before test');
SET LOCAL pmo.bootstrap_change_reference = E' \t\n';
SELECT throws_ok($q$INSERT INTO public.profiles(id,full_name,email,role)
 SELECT id,'Test',email,'lead_pmo' FROM auth.users WHERE id=pg_temp.f('lead')$q$,
 'P0001','bootstrap requires an administrative change reference','blank reference denied');
SELECT is_empty($q$SELECT id FROM public.profiles$q$,'failed bootstrap rolls back profile');
SET LOCAL pmo.bootstrap_change_reference = 'R6-bootstrap';
INSERT INTO public.profiles(id,full_name,email,role)
SELECT id,'Test',email,'lead_pmo' FROM auth.users WHERE id=pg_temp.f('lead');
SELECT ok((SELECT profile_id=pg_temp.f('lead') AND database_session_user='postgres'
 AND change_reference='R6-bootstrap' FROM private.initial_lead_bootstrap_log),'trusted provenance');
SELECT throws_ok($q$INSERT INTO public.profiles(id,full_name,email,role)
 SELECT id,'Other',email,'lead_pmo' FROM auth.users WHERE id=pg_temp.f('other')$q$,
 'P0001','initial Lead PMO bootstrap has already been recorded','second bootstrap denied');
SELECT is((SELECT count(*) FROM public.profiles),1::BIGINT,'exactly one bootstrap profile');
SELECT throws_ok($q$DELETE FROM private.initial_lead_bootstrap_log$q$,
 'P0001','initial Lead PMO bootstrap provenance is append-only','cannot remove marker');
SELECT throws_ok($q$TRUNCATE private.initial_lead_bootstrap_log$q$,
 'P0001','initial Lead PMO bootstrap provenance is append-only','cannot truncate marker');
SELECT is_empty($q$SELECT id FROM public.activity_logs$q$,'no fabricated JWT actor');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
