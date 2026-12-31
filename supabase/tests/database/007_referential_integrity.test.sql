-- R6 / referential_integrity. Disposable, empty R6 database only. Run as postgres with pgTAP installed.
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
SELECT plan(11);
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
DO $$ BEGIN PERFORM public.submit_weekly_update(pg_temp.f('report')); END $$;
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('lead')::TEXT,TRUE); END $$;
DO $$ BEGIN PERFORM public.review_weekly_update(pg_temp.f('report'),'reviewed','OK'); END $$;
INSERT INTO public.projects(project_code,project_name,client,segment,pm_id,health,phase)
VALUES ('P2','Beta','Test','B2G',pg_temp.f('other'),'green','development');
SELECT throws_ok($q$INSERT INTO public.action_items(weekly_update_id,project_id,action_description,owner_id,due_date)
 SELECT pg_temp.f('report'),id,'Wrong',auth.uid(),'2040-01-05' FROM public.projects WHERE project_code='P2'$q$,
 '23503',NULL,'action cannot reference another project report');
SELECT lives_ok($q$INSERT INTO public.action_items(weekly_update_id,project_id,action_description,owner_id,due_date)
 VALUES (pg_temp.f('report'),pg_temp.f('project'),'Valid',auth.uid(),'2040-01-05')$q$,'matching composite reference');
SELECT ok(EXISTS (SELECT FROM pg_constraint WHERE conrelid='public.weekly_updates'::regclass
 AND confrelid='public.weekly_period_projects'::regclass AND convalidated
 AND pg_get_constraintdef(oid) LIKE 'FOREIGN KEY (period_id, project_id, pm_id) REFERENCES %weekly_period_projects(period_id, project_id, assigned_pm_id)%'),
 'validated triple FK links report to snapshot PM');
RESET ROLE;
SELECT throws_ok($q$DELETE FROM public.weekly_updates$q$,'23503',NULL,'cannot orphan reviews or actions');
SELECT throws_ok($q$DELETE FROM public.projects WHERE project_code='P1'$q$,'23503',NULL,'cannot orphan snapshot');
SELECT throws_ok($q$UPDATE public.weekly_period_projects SET assigned_pm_id=pg_temp.f('other')$q$,
 'P0001','weekly period project snapshots are immutable','snapshot reassignment denied');
SELECT throws_ok($q$DELETE FROM public.weekly_period_projects$q$,
 'P0001','weekly period project snapshots are immutable','snapshot deletion denied');
SELECT throws_ok($q$TRUNCATE public.pmo_reviews$q$,'P0001','PMO history cannot be truncated','review truncate denied');
SELECT throws_ok($q$TRUNCATE public.weekly_updates,public.pmo_reviews,public.action_items$q$,
 'P0001','PMO history cannot be truncated','report truncate denied');
SELECT throws_ok($q$TRUNCATE public.weekly_period_projects,public.weekly_updates,public.pmo_reviews,public.action_items$q$,
 'P0001','PMO history cannot be truncated','scope truncate denied');
SELECT is((SELECT count(*) FROM public.weekly_updates),1::BIGINT,'original report intact');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
