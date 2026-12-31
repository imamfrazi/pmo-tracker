-- R7 version evidence. All fixtures, including deliberately incomplete histories,
-- exist only in this rollback-only session on an isolated test target.
\set ON_ERROR_STOP on
BEGIN ISOLATION LEVEL READ COMMITTED;
\ir r7_fixture.inc
SELECT plan(25);
SET LOCAL ROLE authenticated;

SELECT ok(NOT has_function_privilege('authenticated','private.proven_report_version(public.weekly_updates)','EXECUTE')
          AND NOT has_function_privilege('anon','private.proven_report_version(public.weekly_updates)','EXECUTE'),
          'clients cannot call the proof helper');
SELECT ok((SELECT count(*)=2 AND bool_and(prosecdef AND proowner='postgres'::regrole
                       AND proconfig=ARRAY['search_path=pg_catalog'])
           FROM pg_proc WHERE oid IN ('public.review_weekly_update(uuid,text,text)'::regprocedure,
               'private.record_report_version(public.weekly_updates,text,uuid,text,public.weekly_updates)'::regprocedure)),
          'definer ownership and search paths preserved');
SELECT ok(has_function_privilege('authenticated','public.review_weekly_update(uuid,text,text)','EXECUTE')
          AND NOT has_function_privilege('anon','public.review_weekly_update(uuid,text,text)','EXECUTE')
          AND NOT has_function_privilege('authenticated',
              'private.record_report_version(public.weekly_updates,text,uuid,text,public.weekly_updates)','EXECUTE'),
          'only the approved RPC is client callable');

-- Distinct reports for valid, missing, mismatched and repeated submission evidence.
DO $$
DECLARE
    k text;
    new_id uuid;
    start_on date;
BEGIN
    FOREACH k IN ARRAY ARRAY['missing','mismatch','repeat','unlinked'] LOOP
        INSERT INTO public.projects(project_code,project_name,client,segment,pm_id,health,phase)
        VALUES (gen_random_uuid()::text,'R7 ' || k,'Synthetic','B2B',pg_temp.r7_id('pm'),'green','development')
        RETURNING id INTO new_id;
        PERFORM set_config('r7test.' || k || '_project',new_id::text,true);
    END LOOP;
    SELECT coalesce(max(end_date)+1,current_date) INTO start_on FROM public.weekly_periods;
    INSERT INTO public.weekly_periods(period_name,week_number,start_date,end_date,submission_deadline)
    VALUES ('R7 ' || gen_random_uuid()::text,1,start_on,start_on+6,(start_on+7)::timestamptz)
    RETURNING id INTO new_id;
    PERFORM set_config('r7test.period',new_id::text,true);
    PERFORM public.open_weekly_period(new_id);
END $$;

DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.r7_id('pm')::text,true); END $$;
DO $$
DECLARE k text; new_id uuid;
BEGIN
    FOREACH k IN ARRAY ARRAY['valid','missing','mismatch','repeat','unlinked'] LOOP
        INSERT INTO public.weekly_updates(period_id,project_id,pm_id,reporting_date,key_updates,issue_risk,impact)
        SELECT w.id,pg_temp.r7_id(CASE WHEN k='valid' THEN 'project' ELSE k || '_project' END),
               auth.uid(),w.start_date,'first','risk','impact'
        FROM public.weekly_periods w WHERE w.id=pg_temp.r7_id('period')
        RETURNING id INTO STRICT new_id;
        PERFORM set_config('r7test.' || k,new_id::text,true);
        IF k <> 'missing' THEN PERFORM public.submit_weekly_update(new_id); END IF;
    END LOOP;
END $$;

-- The next submission for this report should be version 2. Give it a distinct
-- decision first, so that the content mismatch alone must cause rejection.
DO $$ BEGIN
    PERFORM set_config('request.jwt.claim.sub',pg_temp.r7_id('lead_id')::text,true);
    PERFORM public.review_weekly_update(pg_temp.r7_id('mismatch'),'revision_required','retry');
    PERFORM set_config('request.jwt.claim.sub',pg_temp.r7_id('pm')::text,true);
END $$;

-- Owner-only test setup. Simulate a missing event and a mismatched latest image
-- without altering an existing event or disabling any application guard.
RESET ROLE;
UPDATE public.weekly_updates SET status='submitted'
WHERE id IN (pg_temp.r7_id('missing'),pg_temp.r7_id('mismatch'));
INSERT INTO public.activity_logs(actor_id,entity_type,entity_id,action,description)
SELECT auth.uid(),entity_type,entity_id,'resubmitted',
       jsonb_set(jsonb_set(description::jsonb,'{version}','2'),'{after,impact}','"mismatch"')::text
FROM public.activity_logs WHERE entity_id=pg_temp.r7_id('mismatch') AND action='submitted';

SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.r7_id('lead_id')::text,true); END $$;
SELECT throws_ok($q$SELECT public.review_weekly_update(pg_temp.r7_id('missing'),'reviewed')$q$,
    'P0001','cannot prove report version','missing history rejects ordinary review');
SELECT throws_ok($q$SELECT public.review_weekly_update(pg_temp.r7_id('mismatch'),'revision_required')$q$,
    'P0001','cannot prove report version','inconsistent latest event cannot fall back to older matching content');
SELECT is((SELECT count(*) FROM public.weekly_updates
           WHERE id IN (pg_temp.r7_id('missing'),pg_temp.r7_id('mismatch')) AND status='submitted'),
          2::bigint,'rejected reviews leave both submissions pending');
SELECT is((SELECT count(*) FROM public.pmo_reviews
           WHERE weekly_update_id IN (pg_temp.r7_id('missing'),pg_temp.r7_id('mismatch'))),
          1::bigint,'only the first revision decision persists');
SELECT is((SELECT count(*) FROM public.activity_logs
           WHERE entity_id IN (pg_temp.r7_id('missing'),pg_temp.r7_id('mismatch'))
             AND action IN ('reviewed','revision_required')),
          1::bigint,'rejected decisions add no ordinary audit event');

SELECT lives_ok($q$SELECT public.review_weekly_update(pg_temp.r7_id('repeat'),'revision_required','retry')$q$,
    'initial review accepts a proven version');
RESET ROLE;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.r7_id('pm')::text,true); END $$;
-- Same content and now() as the first submission, but no new submission event.
UPDATE public.weekly_updates SET status='submitted' WHERE id=pg_temp.r7_id('repeat');
SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.r7_id('lead_id')::text,true); END $$;
SELECT throws_ok($q$SELECT public.review_weekly_update(pg_temp.r7_id('repeat'),'reviewed')$q$,
    'P0001','cannot prove report version','already decided version cannot stand in for a missing resubmission');
SELECT is((SELECT count(*) FROM public.pmo_reviews WHERE weekly_update_id=pg_temp.r7_id('repeat')),
          1::bigint,'no duplicate review');

-- A prior correction decision without its version event is not a safe source.
DO $$ BEGIN
    PERFORM public.review_weekly_update(pg_temp.r7_id('unlinked'),'reviewed','first decision');
END $$;
RESET ROLE;
INSERT INTO public.pmo_reviews(weekly_update_id,reviewer_id,review_status,review_notes)
VALUES (pg_temp.r7_id('unlinked'),auth.uid(),'reviewed','synthetic missing version');
SET LOCAL ROLE authenticated;
SELECT throws_ok($q$SELECT public.correct_reviewed_weekly_update(pg_temp.r7_id('unlinked'),
    (SELECT start_date FROM public.weekly_periods WHERE id=pg_temp.r7_id('period')),
    'blocked','risk','impact','missing earlier correction')$q$,
    'P0001','cannot prove report version','unlinked earlier decision prevents correction');
SELECT ok((SELECT key_updates='first' FROM public.weekly_updates WHERE id=pg_temp.r7_id('unlinked'))
          AND (SELECT count(*)=2 FROM public.pmo_reviews WHERE weekly_update_id=pg_temp.r7_id('unlinked'))
          AND NOT EXISTS (SELECT FROM public.activity_logs WHERE entity_id=pg_temp.r7_id('unlinked')
                          AND action='corrected_reviewed_update'), 'unlinked history remains intact');

-- One transaction deliberately shares the same now() across all versions.
SET LOCAL TIME ZONE 'Asia/Jakarta';
SELECT lives_ok($q$SELECT public.review_weekly_update(pg_temp.r7_id('valid'),'revision_required','clarify')$q$,
    'revision links to version 1 even across time zones');
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.r7_id('pm')::text,true); END $$;
UPDATE public.weekly_updates SET key_updates='draft edit' WHERE id=pg_temp.r7_id('valid');
UPDATE public.weekly_updates SET key_updates='second' WHERE id=pg_temp.r7_id('valid');
SELECT lives_ok($q$SELECT public.submit_weekly_update(pg_temp.r7_id('valid'))$q$,'resubmit as version 2');
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.r7_id('lead_id')::text,true); END $$;
SET LOCAL TIME ZONE 'UTC';
SELECT lives_ok($q$SELECT public.review_weekly_update(pg_temp.r7_id('valid'),'reviewed','approved')$q$,
    'review resubmitted version');
SELECT results_eq(
    $q$SELECT a.action,(a.description::jsonb->>'report_version')::bigint
       FROM public.activity_logs a JOIN public.pmo_reviews r
         ON r.weekly_update_id=a.entity_id AND r.id::text=a.description::jsonb->>'review_id'
        AND r.reviewer_id=a.actor_id AND r.review_status=a.action
       WHERE a.entity_id=pg_temp.r7_id('valid') AND a.actor_id=auth.uid()
         AND a.action IN ('revision_required','reviewed') ORDER BY 2$q$,
    $q$VALUES ('revision_required',1::bigint),('reviewed',2::bigint)$q$,
    'both decisions point to the reviewed submission and attributed review UUID');

SELECT lives_ok($q$SELECT public.correct_reviewed_weekly_update(pg_temp.r7_id('valid'),
    (SELECT start_date FROM public.weekly_periods WHERE id=pg_temp.r7_id('period')),
    'third','risk','impact','first fix')$q$,'first correction from reviewed submission');
SELECT lives_ok($q$SELECT public.correct_reviewed_weekly_update(pg_temp.r7_id('valid'),
    (SELECT start_date FROM public.weekly_periods WHERE id=pg_temp.r7_id('period')),
    'fourth','risk','impact','second fix')$q$,'second correction from a proven correction');
SELECT results_eq(
    $q$SELECT (a.description::jsonb->>'previous_report_version')::bigint,
              (a.description::jsonb->>'version')::bigint,
              a.description::jsonb#>>'{before,key_updates}',a.description::jsonb#>>'{after,key_updates}'
       FROM public.activity_logs a JOIN public.pmo_reviews r
         ON r.weekly_update_id=a.entity_id AND r.id::text=a.description::jsonb->>'review_id'
        AND r.reviewer_id=a.actor_id AND r.review_notes=a.description::jsonb->>'reason'
       WHERE a.entity_id=pg_temp.r7_id('valid') AND a.actor_id=auth.uid()
         AND a.action='corrected_reviewed_update' ORDER BY 2$q$,
    $q$VALUES (2::bigint,3::bigint,'second','third'),(3::bigint,4::bigint,'third','fourth')$q$,
    'corrections contain exact source, result, before/after, reviewer and reason');

-- Duplicate evidence makes the source ambiguous. Fail even if both images match.
RESET ROLE;
INSERT INTO public.activity_logs(actor_id,entity_type,entity_id,action,description)
SELECT auth.uid(),entity_type,entity_id,action,description FROM public.activity_logs
WHERE entity_id=pg_temp.r7_id('valid') AND action='corrected_reviewed_update'
  AND description::jsonb->>'version'='4';
SET LOCAL ROLE authenticated;
SELECT throws_ok($q$SELECT public.correct_reviewed_weekly_update(pg_temp.r7_id('valid'),
    (SELECT start_date FROM public.weekly_periods WHERE id=pg_temp.r7_id('period')),
    'blocked','risk','impact','ambiguous')$q$,
    'P0001','cannot prove report version','ambiguous correction source aborts the whole RPC');
SELECT is((SELECT count(*) FROM public.pmo_reviews WHERE weekly_update_id=pg_temp.r7_id('valid')),
          4::bigint,'failed correction leaves all earlier reviews and no new review');
SELECT is((SELECT count(*) FROM public.activity_logs WHERE entity_id=pg_temp.r7_id('valid')
           AND action='corrected_reviewed_update'),3::bigint,'only two real events plus duplicate test fixture');
SELECT ok((SELECT status='reviewed' AND key_updates='fourth' FROM public.weekly_updates
           WHERE id=pg_temp.r7_id('valid')), 'failed correction rolls back row content and status');
RESET ROLE;
SELECT is_empty($q$SELECT weekly_update_id FROM private.review_correction_tokens
    WHERE weekly_update_id=pg_temp.r7_id('valid')$q$,'failed correction leaves no token');
SELECT * FROM finish();
ROLLBACK;
