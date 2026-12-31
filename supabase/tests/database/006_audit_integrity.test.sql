-- R6 / audit_integrity. Disposable, empty R6 database only. Run as postgres with pgTAP installed.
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
SELECT plan(15);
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

UPDATE public.weekly_periods SET period_name='Renamed';
INSERT INTO public.weekly_periods(period_name,week_number,start_date,end_date,submission_deadline)
VALUES ('Discard',2,'2040-01-08','2040-01-14','2040-01-15');
DELETE FROM public.weekly_periods WHERE period_name='Discard';
DO $$ BEGIN PERFORM public.open_weekly_period(pg_temp.f('period')); END $$;
INSERT INTO public.projects(project_code,project_name,client,segment,pm_id,health,phase)
VALUES ('P2','Beta','Test','B2G',pg_temp.f('other'),'green','development');
DO $$ BEGIN
    PERFORM public.add_project_to_open_period(pg_temp.f('period'),(SELECT id FROM public.projects WHERE project_code='P2'),'requested');
    PERFORM public.close_weekly_period(pg_temp.f('period'));
END $$;
SELECT is((SELECT count(*) FROM public.activity_logs a JOIN public.weekly_period_projects s ON s.id=a.entity_id
 WHERE a.action='added_to_scope' AND s.period_id=pg_temp.f('period') AND s.added_reason='requested'),1::BIGINT,'snapshot entity id');
UPDATE public.projects SET health='yellow',phase='maintenance',pm_id=pg_temp.f('other') WHERE project_code='P1';
UPDATE public.projects SET health=health;
INSERT INTO public.action_items(project_id,action_description,owner_id,due_date)
VALUES (pg_temp.f('project'),'Call',auth.uid(),'2040-01-05');
UPDATE public.action_items SET owner_id=pg_temp.f('other'),due_date='2040-01-06',status='done';
INSERT INTO public.weekly_priorities(period_id,priority_number,title) VALUES (pg_temp.f('period'),1,'First');
UPDATE public.weekly_priorities SET title='Focus';
INSERT INTO public.project_documents(project_id,document_name,document_url)
VALUES (pg_temp.f('project'),'Doc','https://example.invalid/omit-this');
UPDATE public.project_documents SET document_url='https://example.invalid/omit-this-too';
DO $$ BEGIN PERFORM public.delete_project_document((SELECT id FROM public.project_documents)); END $$;
SELECT results_eq(
 $q$SELECT action,count(*)::int FROM public.activity_logs GROUP BY action ORDER BY action$q$,
 $q$SELECT * FROM (VALUES ('profile_created',4),('project_created',2),('health_changed',1),
 ('phase_changed',1),('pm_reassigned',1),('period_created',2),('period_updated',1),
 ('draft_deleted',1),('opened',1),('closed',1),('added_to_scope',1),('action_item_created',1),
 ('action_item_updated',1),('priority_created',1),('priority_updated',1),('document_created',1),
 ('document_updated',1),('deleted',1)) AS x(action,n) ORDER BY action$q$,'complete audit without duplicate workflow events');
SELECT ok((SELECT bool_and(actor_id=auth.uid() AND created_at IS NOT NULL) FROM public.activity_logs),'Lead actor and timestamp');
SELECT ok((SELECT description::jsonb->'after' ?& ARRAY['owner_id','due_date','status'] FROM public.activity_logs
 WHERE action='action_item_updated'),'one event contains all action changes');
SELECT is_empty($q$SELECT id FROM public.activity_logs WHERE description LIKE '%omit-this%'$q$,'URL omitted');
RESET ROLE;
SELECT throws_ok($q$INSERT INTO public.activity_logs(actor_id,entity_type,entity_id,action)
 VALUES (pg_temp.f('pm'),'project',pg_temp.f('project'),'fake')$q$,
 'P0001','activity actor must match the authenticated caller','actor spoofing rejected by trigger');
SELECT throws_ok($q$UPDATE public.activity_logs SET action='fake'$q$,'P0001','activity_logs are append-only','audit edit blocked');
SELECT throws_ok($q$DELETE FROM public.activity_logs$q$,'P0001','activity_logs are append-only','audit deletion blocked');
SELECT throws_ok($q$TRUNCATE public.activity_logs$q$,'P0001','PMO history cannot be truncated','audit truncate blocked');
-- Transaction-local fault injection on this disposable fixture only.
CREATE FUNCTION pg_temp.reject_audit() RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN RAISE EXCEPTION 'fixture audit failure'; END $$;
CREATE TRIGGER r6_fault BEFORE INSERT ON public.activity_logs
FOR EACH ROW EXECUTE FUNCTION pg_temp.reject_audit();
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('lead')::TEXT,TRUE); END $$;
SELECT throws_ok($q$UPDATE public.projects SET health='red' WHERE project_code='P1'$q$,
 'P0001','fixture audit failure','audit error propagates');
SELECT is((SELECT health FROM public.projects WHERE project_code='P1'),'yellow','failed audit rolls back Health');
SELECT is((SELECT count(*) FROM public.activity_logs WHERE action='health_changed'),1::BIGINT,'no extra audit on rollback');
SELECT throws_ok($q$SELECT public.manage_profile_access(pg_temp.f('viewer'),'pm',TRUE)$q$,
 'P0001','fixture audit failure','failure also propagates through a definer RPC');
SELECT is((SELECT role FROM public.profiles WHERE id=pg_temp.f('viewer')),'viewer','RPC role mutation rolled back');
SELECT is_empty($q$SELECT id FROM public.activity_logs WHERE action='access_changed'$q$,'no partial role event');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
