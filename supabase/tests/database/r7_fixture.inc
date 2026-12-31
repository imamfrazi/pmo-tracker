-- Included inside the suite's rollback-only transaction, on an isolated target.
-- A populated upgrade requires the operator to identify a verified synthetic Lead.
SET LOCAL search_path = public, extensions, pg_catalog;
CREATE FUNCTION pg_temp.r7_id(k text) RETURNS uuid LANGUAGE sql STABLE AS
$$ SELECT current_setting('r7test.' || k)::uuid $$;

DO $$
DECLARE
    lead_id uuid := nullif(current_setting('r7test.lead_id', true), '')::uuid;
    fixture_id uuid;
    k text;
BEGIN
    IF session_user <> 'postgres' OR current_user <> 'postgres' OR auth.uid() IS NOT NULL THEN
        RAISE EXCEPTION 'requires an isolated postgres test session without a JWT';
    END IF;
    IF lead_id IS NULL THEN
        IF EXISTS (SELECT FROM auth.users) OR EXISTS (SELECT FROM public.profiles)
           OR EXISTS (SELECT FROM private.initial_lead_bootstrap_log) THEN
            RAISE EXCEPTION 'populated fixture requires an explicit r7test.lead_id';
        END IF;
        lead_id := gen_random_uuid();
        INSERT INTO auth.users(id,email) VALUES (lead_id,lead_id::text || '@example.invalid');
        PERFORM set_config('pmo.bootstrap_change_reference','R7-clean-test',true);
        INSERT INTO public.profiles(id,full_name,email,role)
        VALUES (lead_id,'R7 Lead',lead_id::text || '@example.invalid','lead_pmo');
    ELSIF NOT EXISTS (
        SELECT FROM public.profiles p JOIN auth.users u ON u.id=p.id
        WHERE p.id=lead_id AND p.role='lead_pmo' AND p.is_active
          AND u.email LIKE '%@example.invalid'
    ) THEN
        RAISE EXCEPTION 'requires the approved active synthetic Lead';
    END IF;
    PERFORM set_config('r7test.lead_id',lead_id::text,true);
    FOREACH k IN ARRAY ARRAY['pm','candidate'] LOOP
        fixture_id := gen_random_uuid();
        PERFORM set_config('r7test.' || k,fixture_id::text,true);
        INSERT INTO auth.users(id,email) VALUES (fixture_id,fixture_id::text || '@example.invalid');
    END LOOP;
END $$;

SET LOCAL ROLE authenticated;
DO $$ BEGIN PERFORM set_config('request.jwt.claim.sub',pg_temp.r7_id('lead_id')::text,true); END $$;
INSERT INTO public.profiles(id,full_name,email,role,is_active)
VALUES (pg_temp.r7_id('pm'),'R7 PM',pg_temp.r7_id('pm')::text || '@example.invalid','pm',true);

-- Use an unreferenced project so a foreign key cannot mask a missing column grant.
INSERT INTO public.projects(project_code,project_name,client,segment,pm_id,health,phase)
VALUES (pg_temp.r7_id('pm')::text,'R7 portfolio','Synthetic','B2B',pg_temp.r7_id('pm'),'green','development');
DO $$ BEGIN
    PERFORM set_config('r7test.project',
        (SELECT id::text FROM public.projects WHERE project_code=pg_temp.r7_id('pm')::text),true);
END $$;
RESET ROLE;
