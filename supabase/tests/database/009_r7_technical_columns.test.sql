-- R7 technical columns. Run through psql -f in a fresh session.
\set ON_ERROR_STOP on
BEGIN ISOLATION LEVEL READ COMMITTED;
\ir r7_fixture.inc
SELECT plan(28);
SET LOCAL ROLE authenticated;

SELECT ok(NOT has_table_privilege('authenticated','public.projects','INSERT, UPDATE')
           AND NOT has_table_privilege('authenticated','public.profiles','INSERT, UPDATE'),
          'no blanket client write grants');
SELECT ok(NOT EXISTS (
    SELECT FROM pg_roles AS target
    CROSS JOIN (VALUES ('authenticated'),('anon')) AS client(role_name)
    WHERE pg_has_role(client.role_name::name,target.oid,'SET')
      AND (target.rolsuper OR target.rolbypassrls OR
           has_column_privilege(target.oid,'public.projects','id','INSERT, UPDATE') OR
           has_column_privilege(target.oid,'public.projects','created_at','INSERT, UPDATE') OR
           has_column_privilege(target.oid,'public.projects','updated_at','INSERT, UPDATE') OR
           has_column_privilege(target.oid,'public.profiles','created_at','INSERT, UPDATE') OR
           has_column_privilege(target.oid,'public.profiles','updated_at','INSERT, UPDATE'))
), 'no reachable role restores technical writes or bypasses RLS');
SELECT ok(NOT has_any_column_privilege('anon','public.projects','INSERT, UPDATE')
           AND NOT has_any_column_privilege('anon','public.profiles','INSERT, UPDATE'),
          'anonymous has no column writes');
SELECT is((SELECT array_agg(attname::text ORDER BY attnum) FROM pg_attribute
           WHERE attrelid='public.projects'::regclass AND attnum>0 AND NOT attisdropped
             AND has_column_privilege('authenticated',attrelid,attnum,'INSERT')),
          ARRAY['project_code','project_name','client','segment','pm_id','ae_name','health','phase','jira_url','executive_summary_url'],
          'projects effective INSERT allowlist');
SELECT is((SELECT array_agg(attname::text ORDER BY attnum) FROM pg_attribute
           WHERE attrelid='public.projects'::regclass AND attnum>0 AND NOT attisdropped
             AND has_column_privilege('authenticated',attrelid,attnum,'UPDATE')),
          ARRAY['project_code','project_name','client','segment','pm_id','ae_name','health','phase','jira_url','executive_summary_url'],
          'projects effective UPDATE allowlist');
SELECT is((SELECT array_agg(attname::text ORDER BY attnum) FROM pg_attribute
           WHERE attrelid='public.profiles'::regclass AND attnum>0 AND NOT attisdropped
             AND has_column_privilege('authenticated',attrelid,attnum,'INSERT')),
          ARRAY['id','full_name','email','role','is_active'],
          'profiles effective INSERT allowlist');
SELECT is((SELECT array_agg(attname::text ORDER BY attnum) FROM pg_attribute
           WHERE attrelid='public.profiles'::regclass AND attnum>0 AND NOT attisdropped
             AND has_column_privilege('authenticated',attrelid,attnum,'UPDATE')),
          ARRAY['full_name','email'],
          'profiles effective UPDATE allowlist');

SELECT ok((SELECT id IS NOT NULL AND created_at=now() AND updated_at=now()
           FROM public.projects WHERE id=pg_temp.r7_id('project')), 'database generated project identity and clocks');
SELECT ok((SELECT role='pm' AND is_active AND created_at=now() AND updated_at=now()
           FROM public.profiles WHERE id=pg_temp.r7_id('pm')), 'provisioning retains Auth UUID, initial access and clocks');

-- Snapshot the affected rows and audit count as Lead. Recheck after all rejected payloads.
DO $$ BEGIN
    PERFORM set_config('r7test.project_before',(SELECT to_jsonb(p)::text FROM public.projects p
        WHERE id=pg_temp.r7_id('project')),true);
    PERFORM set_config('r7test.profile_before',(SELECT to_jsonb(p)::text FROM public.profiles p
        WHERE id=pg_temp.r7_id('pm')),true);
    PERFORM set_config('r7test.audit_before',(SELECT count(*)::text FROM public.activity_logs),true);
END $$;
SELECT throws_ok($q$INSERT INTO public.projects(project_code,project_name,client,segment,pm_id,health,phase,id)
    VALUES (pg_temp.r7_id('candidate')::text,'Bad','Synthetic','B2B',pg_temp.r7_id('pm'),'green','development',gen_random_uuid())$q$,
    '42501',NULL,'deny projects.id on insert');
SELECT throws_ok($q$UPDATE public.projects SET health='red', id=gen_random_uuid()
    WHERE id=pg_temp.r7_id('project')$q$,
    '42501',NULL,'deny projects.id even with a business edit');
SELECT throws_ok($q$INSERT INTO public.projects(project_code,project_name,client,segment,pm_id,health,phase,created_at)
    VALUES (pg_temp.r7_id('candidate')::text,'Bad','Synthetic','B2B',pg_temp.r7_id('pm'),'green','development','2001-01-01 00:00+00')$q$,
    '42501',NULL,'deny projects.created_at on insert');
SELECT throws_ok($q$UPDATE public.projects SET health='red', created_at='2001-01-01 00:00+00'
    WHERE id=pg_temp.r7_id('project')$q$,
    '42501',NULL,'deny projects.created_at even with a business edit');
SELECT throws_ok($q$INSERT INTO public.projects(project_code,project_name,client,segment,pm_id,health,phase,updated_at)
    VALUES (pg_temp.r7_id('candidate')::text,'Bad','Synthetic','B2B',pg_temp.r7_id('pm'),'green','development','2001-01-01 00:00+00')$q$,
    '42501',NULL,'deny projects.updated_at on insert');
SELECT throws_ok($q$UPDATE public.projects SET health='red', updated_at='2001-01-01 00:00+00'
    WHERE id=pg_temp.r7_id('project')$q$,
    '42501',NULL,'deny projects.updated_at even with a business edit');
SELECT throws_ok($q$INSERT INTO public.profiles(id,full_name,email,role,is_active,created_at)
    VALUES (pg_temp.r7_id('candidate'),'Bad',pg_temp.r7_id('candidate')::text || '@example.invalid','viewer',false,'2001-01-01 00:00+00')$q$,
    '42501',NULL,'deny profiles.created_at on insert');
SELECT throws_ok($q$UPDATE public.profiles SET full_name='Bad', created_at='2001-01-01 00:00+00'
    WHERE id=pg_temp.r7_id('pm')$q$,
    '42501',NULL,'deny profiles.created_at even with a business edit');
SELECT throws_ok($q$INSERT INTO public.profiles(id,full_name,email,role,is_active,updated_at)
    VALUES (pg_temp.r7_id('candidate'),'Bad',pg_temp.r7_id('candidate')::text || '@example.invalid','viewer',false,'2001-01-01 00:00+00')$q$,
    '42501',NULL,'deny profiles.updated_at on insert');
SELECT throws_ok($q$UPDATE public.profiles SET full_name='Bad', updated_at='2001-01-01 00:00+00'
    WHERE id=pg_temp.r7_id('pm')$q$,
    '42501',NULL,'deny profiles.updated_at even with a business edit');

SELECT ok(NOT EXISTS (SELECT FROM public.profiles WHERE id=pg_temp.r7_id('candidate'))
          AND NOT EXISTS (SELECT FROM public.projects WHERE project_code=pg_temp.r7_id('candidate')::text),
          'denied inserts left no rows');
SELECT is((SELECT to_jsonb(p)::text FROM public.projects p WHERE id=pg_temp.r7_id('project')),
          current_setting('r7test.project_before'),'denied updates left project intact');
SELECT is((SELECT to_jsonb(p)::text FROM public.profiles p WHERE id=pg_temp.r7_id('pm')),
          current_setting('r7test.profile_before'),'denied updates left profile intact');
SELECT is((SELECT count(*)::text FROM public.activity_logs),current_setting('r7test.audit_before'),
          'denied writes appended no audit events');

INSERT INTO public.profiles(id,full_name,email,role,is_active)
VALUES (pg_temp.r7_id('candidate'),'R7 viewer',pg_temp.r7_id('candidate')::text || '@example.invalid','viewer',false);
SELECT ok((SELECT role='viewer' AND NOT is_active FROM public.profiles WHERE id=pg_temp.r7_id('candidate')),
          'Lead provisions an initially inactive Auth identity');
SELECT is((SELECT count(*) FROM public.activity_logs WHERE entity_id=pg_temp.r7_id('candidate')
           AND action='profile_created' AND actor_id=auth.uid()),1::bigint,'one attributed provisioning event');
UPDATE public.profiles SET full_name='Updated PM' WHERE id=pg_temp.r7_id('pm');
SELECT is((SELECT full_name FROM public.profiles WHERE id=pg_temp.r7_id('pm')),'Updated PM','Lead edits profile');
UPDATE public.projects SET health='yellow',phase='maintenance',ae_name='Synthetic AE'
WHERE id=pg_temp.r7_id('project');
SELECT ok((SELECT health='yellow' AND phase='maintenance' AND ae_name='Synthetic AE'
                  AND created_at=now() AND updated_at=now()
           FROM public.projects WHERE id=pg_temp.r7_id('project')), 'portfolio edit retains database timestamps');
SELECT is((SELECT count(*) FROM public.activity_logs WHERE entity_id=pg_temp.r7_id('project')
           AND action IN ('health_changed','phase_changed') AND actor_id=auth.uid()),2::bigint,
          'attributed project events survive narrowed grants');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
