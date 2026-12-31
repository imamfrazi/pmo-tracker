-- R6 / profiles_projects. Disposable, empty R6 database only. Run as postgres with pgTAP installed.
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

SELECT is((SELECT count(*) FROM public.profiles WHERE role='lead_pmo' AND is_active),1::BIGINT,'fixture has exactly one active Lead');
SELECT throws_ok($q$SELECT public.manage_profile_access(auth.uid(),'viewer',TRUE)$q$,
 'P0001','cannot demote or deactivate the last active lead_pmo','last Lead demotion blocked');
SELECT throws_ok($q$SELECT public.manage_profile_access(auth.uid(),'lead_pmo',FALSE)$q$,
 'P0001','cannot demote or deactivate the last active lead_pmo','last Lead deactivation blocked');
INSERT INTO public.projects(project_code,project_name,client,segment,pm_id,health,phase)
VALUES ('P1','Alpha','Test','B2B',pg_temp.f('pm'),'green','development');
DO $$ BEGIN PERFORM set_config('fixture.project',(SELECT id::TEXT FROM public.projects WHERE project_code='P1'),TRUE); END $$;

SELECT throws_ok($q$SELECT public.manage_profile_access(pg_temp.f('pm'),'viewer',TRUE)$q$,
 'P0001','reassign all active projects before demoting or deactivating a PM','assigned PM cannot be demoted');
SELECT throws_ok($q$SELECT public.manage_profile_access(pg_temp.f('pm'),'pm',FALSE)$q$,
 'P0001','reassign all active projects before demoting or deactivating a PM','assigned PM cannot be disabled');
INSERT INTO public.weekly_periods(period_name,week_number,start_date,end_date,submission_deadline)
VALUES ('W1',1,'2040-01-01','2040-01-07','2040-01-08 12:00+00');
DO $$ BEGIN PERFORM set_config('fixture.period',(SELECT id::TEXT FROM public.weekly_periods WHERE period_name='W1'),TRUE); END $$;

DO $$ BEGIN PERFORM public.open_weekly_period(pg_temp.f('period')); END $$;
UPDATE public.projects SET pm_id=pg_temp.f('other') WHERE project_code='P1';
SELECT throws_ok($q$SELECT public.manage_profile_access(pg_temp.f('pm'),'pm',FALSE)$q$,
 'P0001','PM has unresolved reporting obligations in an open period','missing report blocks deactivation');
SELECT throws_ok($q$SELECT public.manage_profile_access(pg_temp.f('pm'),'lead_pmo',TRUE)$q$,
 'P0001','PM has unresolved reporting obligations in an open period','unresolved obligation blocks role change');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('pm')::TEXT,TRUE); END $$;
DO $$
DECLARE v_id UUID;
BEGIN
    INSERT INTO public.weekly_updates(period_id,project_id,pm_id,reporting_date,key_updates,issue_risk,impact)
    VALUES (pg_temp.f('period'),pg_temp.f('project'),auth.uid(),'2040-01-04','first','risk','impact')
    RETURNING id INTO STRICT v_id;
    PERFORM set_config('fixture.report',v_id::TEXT,TRUE);
END $$;
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('lead')::TEXT,TRUE); END $$;
SELECT throws_ok($q$SELECT public.manage_profile_access(pg_temp.f('pm'),'pm',FALSE)$q$,
 'P0001','PM has unresolved reporting obligations in an open period','draft blocks deactivation');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('pm')::TEXT,TRUE); END $$;
DO $$ BEGIN PERFORM public.submit_weekly_update(pg_temp.f('report')); END $$;
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('lead')::TEXT,TRUE); END $$;
SELECT throws_ok($q$SELECT public.manage_profile_access(pg_temp.f('pm'),'pm',FALSE)$q$,
 'P0001','PM has unresolved reporting obligations in an open period','submitted blocks deactivation');
DO $$ BEGIN PERFORM public.review_weekly_update(pg_temp.f('report'),'revision_required','clarify'); END $$;
SELECT throws_ok($q$SELECT public.manage_profile_access(pg_temp.f('pm'),'pm',FALSE)$q$,
 'P0001','PM has unresolved reporting obligations in an open period','revision blocks deactivation');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('pm')::TEXT,TRUE); END $$;
DO $$ BEGIN PERFORM public.submit_weekly_update(pg_temp.f('report')); END $$;
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('lead')::TEXT,TRUE); END $$;
DO $$ BEGIN PERFORM public.review_weekly_update(pg_temp.f('report'),'reviewed','OK'); END $$;
SELECT lives_ok($q$SELECT public.manage_profile_access(pg_temp.f('pm'),'pm',FALSE)$q$,'reviewed and reassigned PM can deactivate');
SELECT ok((SELECT NOT is_active FROM public.profiles WHERE id=pg_temp.f('pm')),'PM actually inactive');
SELECT throws_ok($q$UPDATE public.projects SET pm_id=pg_temp.f('pm')$q$,
 'P0001','project assignee must be an active pm profile','cannot assign inactive PM');
SELECT is((SELECT count(*) FROM public.activity_logs WHERE action='access_changed' AND actor_id=auth.uid()),1::BIGINT,'only successful access change logged');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
