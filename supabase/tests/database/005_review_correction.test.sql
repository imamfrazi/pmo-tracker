-- R6 / review_correction. Disposable, empty R6 database only. Run as postgres with pgTAP installed.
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
SELECT plan(20);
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
DO $$ BEGIN PERFORM public.review_weekly_update(pg_temp.f('report'),'revision_required','clarify'); END $$;
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('pm')::TEXT,TRUE); END $$;
UPDATE public.weekly_updates SET key_updates='intermediate';
UPDATE public.weekly_updates SET key_updates='second';
DO $$ BEGIN PERFORM public.submit_weekly_update(pg_temp.f('report')); END $$;
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('lead')::TEXT,TRUE); END $$;
DO $$ BEGIN PERFORM public.review_weekly_update(pg_temp.f('report'),'reviewed','OK'); END $$;
SELECT is((SELECT count(*) FROM public.pmo_reviews),2::BIGINT,'both review decisions retained');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('pm')::TEXT,TRUE); END $$;
UPDATE public.weekly_updates SET key_updates='forbidden';
SELECT is((SELECT key_updates FROM public.weekly_updates),'second','PM cannot edit reviewed');
SELECT throws_ok($q$SELECT public.correct_reviewed_weekly_update(pg_temp.f('report'),'2040-01-04','new','risk','impact','reason')$q$,
 '42501',NULL,'PM correction denied');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('lead')::TEXT,TRUE); END $$;
SELECT throws_ok($q$SELECT public.correct_reviewed_weekly_update(pg_temp.f('report'),'2040-01-04','second','risk','impact','unchanged')$q$,
 'P0001','correction must change the report','no-op rejected');
SELECT throws_ok($q$SELECT public.correct_reviewed_weekly_update(pg_temp.f('report'),'2040-01-04','third','risk','impact',E'\t\n')$q$,
 'P0001','correction requires complete report and reason','whitespace reason rejected');
SELECT is((SELECT count(*) FROM public.pmo_reviews),2::BIGINT,'invalid corrections create no review');
SELECT is((SELECT count(*) FROM public.activity_logs WHERE action='corrected_reviewed_update'),0::BIGINT,'no invalid correction audit');
RESET ROLE;
SELECT is((SELECT count(*) FROM private.review_correction_tokens),0::BIGINT,'no leftover token');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.f('lead')::TEXT,TRUE); END $$;
SELECT lives_ok($q$SELECT public.correct_reviewed_weekly_update(pg_temp.f('report'),'2040-01-04','third','risk','impact','verified')$q$,'valid correction');
SELECT is((SELECT count(*) FROM public.pmo_reviews),3::BIGINT,'correction appends exactly one review');
SELECT ok((SELECT status='reviewed' AND key_updates='third' FROM public.weekly_updates),'reviewed state preserved');
SELECT results_eq(
 $q$SELECT (description::jsonb->>'version')::int,action,description::jsonb#>>'{before,key_updates}',
           description::jsonb#>>'{after,key_updates}',actor_id,description::jsonb->>'reason'
    FROM public.activity_logs WHERE entity_id=pg_temp.f('report')
    AND action IN ('submitted','resubmitted','corrected_reviewed_update') ORDER BY 1$q$,
 $q$VALUES (1,'submitted',NULL::text,'first',pg_temp.f('pm'),NULL::text),
           (2,'resubmitted','first','second',pg_temp.f('pm'),NULL::text),
           (3,'corrected_reviewed_update','second','third',pg_temp.f('lead'),'verified')$q$,
 'deterministic submission history excludes draft edits and retains original values');
SELECT is((SELECT count(*) FROM public.activity_logs WHERE action IN ('reviewed','revision_required') AND actor_id=auth.uid()),2::BIGINT,'review audit events');
RESET ROLE;
SELECT is((SELECT count(*) FROM private.review_correction_tokens),0::BIGINT,'token consumed by correction');
SELECT ok(NOT private.consume_review_correction_token(pg_temp.f('report')),'token cannot be reused');
SELECT throws_ok($q$UPDATE public.weekly_updates SET impact='tamper'$q$,
 'P0001','reviewed updates may only be corrected through the Lead PMO correction RPC','direct correction rejected even by trusted role without token');
INSERT INTO private.review_correction_tokens VALUES
 (txid_current(),pg_backend_pid(),pg_temp.f('report'),pg_temp.f('pm')),
 (txid_current(),pg_backend_pid()+1,pg_temp.f('report'),auth.uid()),
 (txid_current()+1,pg_backend_pid(),pg_temp.f('report'),auth.uid()),
 (txid_current(),pg_backend_pid(),gen_random_uuid(),auth.uid());
SELECT ok(NOT private.consume_review_correction_token(pg_temp.f('report')),'actor, PID, transaction and report mismatches rejected');
SELECT is((SELECT count(*) FROM private.review_correction_tokens),4::BIGINT,'mismatched fixture tokens untouched');
SELECT throws_ok($q$DELETE FROM public.pmo_reviews$q$,'P0001','PMO review history is append-only','review deletion rejected');
SELECT throws_ok($q$UPDATE public.pmo_reviews SET review_notes='tamper'$q$,'P0001','PMO review history is append-only','review edit rejected');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
