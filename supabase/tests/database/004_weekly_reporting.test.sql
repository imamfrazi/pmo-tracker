-- R6 / weekly_reporting. Disposable, empty R6 database only. Run as postgres with pgTAP installed.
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
SELECT plan(13);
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

INSERT INTO public.projects(project_code,project_name,client,segment,pm_id,health,phase)
VALUES ('P2','Beta','Test','B2G',pg_temp.f('other'),'yellow','development');
INSERT INTO public.weekly_periods(period_name,week_number,start_date,end_date,submission_deadline)
VALUES ('W1',1,'2040-01-01','2040-01-07','2040-01-08 12:00+00');
DO $$ BEGIN PERFORM set_config('fixture.period',(SELECT id::TEXT FROM public.weekly_periods WHERE period_name='W1'),TRUE); END $$;

DO $$ BEGIN PERFORM public.open_weekly_period(pg_temp.f('period')); END $$;
INSERT INTO public.action_items(project_id,action_description,owner_id,due_date)
VALUES (pg_temp.f('project'),'Call',auth.uid(),'2040-01-05');
INSERT INTO public.project_documents(project_id,document_name,document_url)
VALUES (pg_temp.f('project'),'Reference','https://example.invalid');
UPDATE public.projects SET pm_id=pg_temp.f('other') WHERE project_code='P1';
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('pm')::TEXT,TRUE); END $$;
SELECT is((SELECT count(*) FROM public.projects),0::BIGINT,'former PM sees neither master project');
SELECT is((SELECT count(*) FROM public.action_items),0::BIGINT,'former PM cannot see actions');
SELECT is((SELECT count(*) FROM public.project_documents),0::BIGINT,'former PM cannot see documents');
SELECT is((SELECT count(*) FROM public.weekly_periods),1::BIGINT,'period visible via snapshot');
SELECT is((SELECT string_agg(project_code,',') FROM public.get_reporting_project_metadata(pg_temp.f('period'))),'P1','only assigned snapshot metadata');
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
SELECT is((SELECT status FROM public.weekly_updates WHERE id=pg_temp.f('report')),'draft','INSERT RETURNING captured a readable draft');
SELECT throws_ok($q$INSERT INTO public.weekly_updates(period_id,project_id,pm_id)
 VALUES (pg_temp.f('period'),pg_temp.f('project'),auth.uid())$q$,'23505',NULL,'duplicate draft denied');
UPDATE public.weekly_updates SET issue_risk=E' \n\t ' WHERE id=pg_temp.f('report');
SELECT throws_ok($q$SELECT public.submit_weekly_update(pg_temp.f('report'))$q$,
 'P0001','submitted updates require key_updates, issue_risk, and impact','whitespace rejected');
UPDATE public.weekly_updates SET issue_risk='risk' WHERE id=pg_temp.f('report');
DO $$ BEGIN PERFORM public.submit_weekly_update(pg_temp.f('report')); END $$;
SELECT is((SELECT status FROM public.weekly_updates WHERE id=pg_temp.f('report')),'submitted','snapshot PM submitted');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('other')::TEXT,TRUE); END $$;
SELECT is((SELECT count(*) FROM public.weekly_updates),0::BIGINT,'current PM has no access to former report');
SELECT throws_ok($q$SELECT public.submit_weekly_update(pg_temp.f('report'))$q$,
 'P0001','own update in open period required','current assignment cannot submit for old snapshot');
SELECT throws_ok($q$INSERT INTO public.weekly_updates(period_id,project_id,pm_id)
 VALUES (pg_temp.f('period'),pg_temp.f('project'),auth.uid())$q$,
 'P0001','PM must own the period snapshot assignment','current assignment cannot draft for old snapshot');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('viewer')::TEXT,TRUE); END $$;
SELECT is((SELECT count(*) FROM public.get_reporting_project_metadata(pg_temp.f('period'))),2::BIGINT,'viewer reads full period');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
