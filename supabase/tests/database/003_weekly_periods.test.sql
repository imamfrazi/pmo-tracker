-- R6 / weekly_periods. Disposable, empty R6 database only. Run as postgres with pgTAP installed.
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
SELECT plan(17);
SET LOCAL pmo.bootstrap_change_reference = 'R6-isolated-fixture';
INSERT INTO public.profiles(id,full_name,email,role)
SELECT id,'Test Lead',email,'lead_pmo' FROM auth.users WHERE id = pg_temp.f('lead');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('lead')::TEXT,TRUE); END $$;
INSERT INTO public.profiles(id,full_name,email,role,is_active)
SELECT pg_temp.f(k),k,pg_temp.f(k)::TEXT || '@example.invalid',
       CASE WHEN k IN ('pm','other') THEN 'pm' ELSE 'viewer' END, k <> 'inactive'
FROM unnest(ARRAY['pm','other','viewer','inactive']) AS t(k);

INSERT INTO public.projects(project_code,project_name,client,segment,pm_id,health,phase)
VALUES ('P1','Alpha','Test','B2B',pg_temp.f('pm'),'green','development');
DO $$ BEGIN PERFORM set_config('fixture.project',(SELECT id::TEXT FROM public.projects WHERE project_code='P1'),TRUE); END $$;

INSERT INTO public.weekly_periods(period_name,week_number,start_date,end_date,submission_deadline)
VALUES ('W1',1,'2040-01-01','2040-01-07','2040-01-08 12:00+00');
DO $$ BEGIN PERFORM set_config('fixture.period',(SELECT id::TEXT FROM public.weekly_periods WHERE period_name='W1'),TRUE); END $$;

SELECT ok((SELECT status='draft' AND created_by=auth.uid() FROM public.weekly_periods WHERE period_name='W1'),'five columns yield an attributed draft');
SELECT throws_ok($q$INSERT INTO public.weekly_periods(status) VALUES ('draft')$q$,'42501',NULL,'explicit status denied');
SELECT throws_ok($q$INSERT INTO public.weekly_periods(created_by) VALUES (auth.uid())$q$,'42501',NULL,'explicit creator denied');
SELECT throws_ok($q$UPDATE public.weekly_periods SET status='open'$q$,'42501',NULL,'direct opening denied');
SELECT throws_ok($q$INSERT INTO public.weekly_periods(period_name,week_number,start_date,end_date,submission_deadline)
 VALUES ('Overlap',2,'2040-01-07','2040-01-10','2040-01-11')$q$,
 'P0001','weekly period date ranges may not overlap','inclusive boundary overlap');
INSERT INTO public.weekly_periods(period_name,week_number,start_date,end_date,submission_deadline)
VALUES ('Adjacent',2,'2040-01-08','2040-01-10','2040-01-11');
SELECT is((SELECT count(*) FROM public.weekly_periods),2::BIGINT,'adjacent short period allowed');
INSERT INTO public.weekly_priorities(period_id,priority_number,title)
SELECT id,1,'Test' FROM public.weekly_periods WHERE period_name='Adjacent';
SELECT throws_ok($q$DELETE FROM public.weekly_periods WHERE period_name='Adjacent'$q$,
 'P0001','draft period still has dependencies','draft priority retained');
DO $$ BEGIN PERFORM public.open_weekly_period(pg_temp.f('period')); END $$;
SELECT throws_ok($q$DELETE FROM public.weekly_periods WHERE period_name='W1'$q$,
 'P0001','open or closed periods cannot be deleted','open deletion denied');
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
DO $$ BEGIN PERFORM public.submit_weekly_update(pg_temp.f('report')); END $$;
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('lead')::TEXT,TRUE); END $$;
SELECT throws_ok($q$SELECT public.close_weekly_period(pg_temp.f('period'))$q$,
 'P0001','period has outstanding submissions','submitted blocks close');
DO $$ BEGIN PERFORM public.review_weekly_update(pg_temp.f('report'),'revision_required','clarify'); END $$;
SELECT throws_ok($q$SELECT public.close_weekly_period(pg_temp.f('period'))$q$,
 'P0001','period has outstanding submissions','revision blocks close');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('pm')::TEXT,TRUE); END $$;
DO $$ BEGIN PERFORM public.submit_weekly_update(pg_temp.f('report')); END $$;
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('lead')::TEXT,TRUE); END $$;
DO $$ BEGIN PERFORM public.review_weekly_update(pg_temp.f('report'),'reviewed','OK'); END $$;
DO $$ BEGIN PERFORM public.close_weekly_period(pg_temp.f('period')); END $$;
SELECT throws_ok($q$DELETE FROM public.weekly_periods WHERE period_name='W1'$q$,
 'P0001','open or closed periods cannot be deleted','closed deletion denied');
INSERT INTO public.projects(project_code,project_name,client,segment,pm_id,health,phase)
VALUES ('P2','Beta','Test','B2G',pg_temp.f('pm'),'green','development');
DO $$ BEGIN PERFORM set_config('fixture.period',(SELECT id::TEXT FROM public.weekly_periods WHERE period_name='Adjacent'),TRUE); END $$;
DO $$ BEGIN PERFORM public.open_weekly_period(pg_temp.f('period')); END $$;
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
SELECT lives_ok($q$SELECT public.close_weekly_period(pg_temp.f('period'))$q$,'draft plus missing report allow close');
SELECT is((SELECT count(*) FROM public.weekly_period_projects WHERE period_id=pg_temp.f('period')),2::BIGINT,'two obligations retained');
SELECT is((SELECT status FROM public.weekly_updates WHERE id=pg_temp.f('report')),'draft','closing leaves draft untouched');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('pm')::TEXT,TRUE); END $$;
SELECT throws_ok($q$SELECT public.submit_weekly_update(pg_temp.f('report'))$q$,
 'P0001','own update in open period required','closed submission denied');
UPDATE public.weekly_updates SET key_updates='forbidden' WHERE id=pg_temp.f('report');
SELECT is((SELECT key_updates FROM public.weekly_updates WHERE id=pg_temp.f('report')),'first','closed edit filtered');
SELECT throws_ok($q$INSERT INTO public.weekly_updates(period_id,project_id,pm_id)
 SELECT period_id,project_id,assigned_pm_id FROM public.weekly_period_projects
 WHERE period_id=pg_temp.f('period') AND project_id<>pg_temp.f('project')$q$,
 'P0001','weekly updates require an open period','closed insert denied');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
