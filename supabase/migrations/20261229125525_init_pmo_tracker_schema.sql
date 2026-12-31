-- PMO Tracker — initial PostgreSQL schema, RLS, and workflow foundation (Revision 6).
-- Source: PMO Tracker PRD v1.1 Final.

-- 1. Profiles
CREATE TABLE public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id),
    full_name TEXT NOT NULL,
    email TEXT NOT NULL UNIQUE,
    role TEXT NOT NULL CHECK (role IN ('lead_pmo', 'pm', 'viewer')),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 2. Project portfolio. Health and phase have no implicit business defaults.
CREATE TABLE public.projects (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_code TEXT NOT NULL UNIQUE,
    project_name TEXT NOT NULL,
    client TEXT NOT NULL,
    segment TEXT NOT NULL CHECK (segment IN ('B2B', 'B2G')),
    pm_id UUID NOT NULL REFERENCES public.profiles(id),
    ae_name TEXT,
    health TEXT NOT NULL CHECK (health IN ('green', 'yellow', 'red')),
    phase TEXT NOT NULL CHECK (phase IN ('discovery', 'development', 'maintenance', 'discontinue')),
    jira_url TEXT,
    executive_summary_url TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 3. Weekly reporting periods
CREATE TABLE public.weekly_periods (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    period_name TEXT NOT NULL,
    week_number INTEGER NOT NULL CHECK (week_number > 0),
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    submission_deadline TIMESTAMPTZ NOT NULL,
    status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'open', 'closed')),
    created_by UUID NOT NULL REFERENCES public.profiles(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT weekly_periods_valid_dates CHECK (end_date >= start_date)
);

-- 4. Immutable reporting scope/assignment snapshot
CREATE TABLE public.weekly_period_projects (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    period_id UUID NOT NULL REFERENCES public.weekly_periods(id),
    project_id UUID NOT NULL REFERENCES public.projects(id),
    assigned_pm_id UUID NOT NULL REFERENCES public.profiles(id),
    is_required BOOLEAN NOT NULL DEFAULT TRUE,
    added_reason TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT weekly_period_projects_unique UNIQUE (period_id, project_id),
    CONSTRAINT weekly_period_projects_assignment_unique UNIQUE (period_id, project_id, assigned_pm_id)
);

-- 5. One mutable submission per project and period; reviews are stored separately.
CREATE TABLE public.weekly_updates (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    period_id UUID NOT NULL,
    project_id UUID NOT NULL,
    pm_id UUID NOT NULL,
    reporting_date DATE NOT NULL DEFAULT CURRENT_DATE,
    key_updates TEXT,
    issue_risk TEXT,
    impact TEXT,
    status TEXT NOT NULL DEFAULT 'draft'
        CHECK (status IN ('draft', 'submitted', 'revision_required', 'reviewed')),
    submitted_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT weekly_updates_one_per_project_period UNIQUE (period_id, project_id),
    CONSTRAINT weekly_updates_snapshot_assignment_fk
        FOREIGN KEY (period_id, project_id, pm_id)
        REFERENCES public.weekly_period_projects (period_id, project_id, assigned_pm_id),
    CONSTRAINT weekly_updates_id_project_unique UNIQUE (id, project_id)
);

-- 6. Append-only review events. reviewed_at means event time for either decision.
CREATE TABLE public.pmo_reviews (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    weekly_update_id UUID NOT NULL REFERENCES public.weekly_updates(id),
    reviewer_id UUID NOT NULL REFERENCES public.profiles(id),
    review_status TEXT NOT NULL CHECK (review_status IN ('reviewed', 'revision_required')),
    review_notes TEXT,
    reviewed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 7. Management action items, optionally linked to a weekly update.
CREATE TABLE public.action_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    weekly_update_id UUID,
    project_id UUID NOT NULL REFERENCES public.projects(id),
    action_description TEXT NOT NULL,
    owner_id UUID NOT NULL REFERENCES public.profiles(id),
    due_date DATE NOT NULL,
    status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'in_progress', 'done')),
    created_by UUID NOT NULL REFERENCES public.profiles(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT action_items_update_project_fk
        FOREIGN KEY (weekly_update_id, project_id)
        REFERENCES public.weekly_updates (id, project_id)
);

-- 8. Weekly PMO Focus
CREATE TABLE public.weekly_priorities (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    period_id UUID NOT NULL REFERENCES public.weekly_periods(id),
    priority_number INTEGER NOT NULL CHECK (priority_number BETWEEN 1 AND 5),
    title TEXT NOT NULL,
    description TEXT,
    created_by UUID NOT NULL REFERENCES public.profiles(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT weekly_priorities_unique_number UNIQUE (period_id, priority_number)
);

-- 9. Audit events
CREATE TABLE public.activity_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    actor_id UUID NOT NULL REFERENCES public.profiles(id),
    entity_type TEXT NOT NULL,
    entity_id UUID NOT NULL,
    action TEXT NOT NULL,
    description TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 10. External project document references; no file storage is introduced.
CREATE TABLE public.project_documents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id UUID NOT NULL REFERENCES public.projects(id),
    document_name TEXT NOT NULL,
    document_type TEXT,
    document_url TEXT NOT NULL,
    created_by UUID NOT NULL REFERENCES public.profiles(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Indexes: PRD-recommended access paths plus uncovered referencing FK columns.
CREATE INDEX idx_projects_pm_segment_health_phase
    ON public.projects (pm_id, segment, health, phase);
CREATE INDEX idx_weekly_period_projects_period_pm
    ON public.weekly_period_projects (period_id, assigned_pm_id);
-- Deactivation checks start with the assigned PM, across all open periods.
CREATE INDEX idx_required_scope_pm ON public.weekly_period_projects (assigned_pm_id, period_id)
    WHERE is_required;
CREATE INDEX idx_weekly_period_projects_project
    ON public.weekly_period_projects (project_id);
CREATE INDEX idx_weekly_updates_period_pm_status
    ON public.weekly_updates (period_id, pm_id, status);
CREATE INDEX idx_weekly_updates_project
    ON public.weekly_updates (project_id);
CREATE INDEX idx_pmo_reviews_update
    ON public.pmo_reviews (weekly_update_id);
CREATE INDEX idx_pmo_reviews_reviewer
    ON public.pmo_reviews (reviewer_id);
CREATE INDEX idx_action_items_project_owner_due_status
    ON public.action_items (project_id, owner_id, due_date, status);
CREATE INDEX idx_action_items_owner
    ON public.action_items (owner_id);
CREATE INDEX idx_action_items_weekly_update
    ON public.action_items (weekly_update_id);
CREATE INDEX idx_action_items_created_by
    ON public.action_items (created_by);
CREATE INDEX idx_weekly_priorities_period
    ON public.weekly_priorities (period_id);
CREATE INDEX idx_activity_logs_actor
    ON public.activity_logs (actor_id);
CREATE INDEX idx_activity_logs_entity
    ON public.activity_logs (entity_type, entity_id);
CREATE INDEX idx_project_documents_project
    ON public.project_documents (project_id);
CREATE INDEX idx_project_documents_created_by
    ON public.project_documents (created_by);
CREATE INDEX idx_weekly_periods_created_by
    ON public.weekly_periods (created_by);

-- Concurrency-safe inclusive date-range exclusion; daterange GiST is built in.
ALTER TABLE public.weekly_periods
    ADD CONSTRAINT weekly_periods_no_overlap
    EXCLUDE USING gist ((daterange(start_date, end_date, '[]')) WITH &&);

-- Helpers live outside PostgREST's exposed public schema. PostgreSQL's trusted
-- postgres owner bypasses RLS for these narrowly scoped authorization lookups.
CREATE SCHEMA IF NOT EXISTS private AUTHORIZATION postgres;
ALTER SCHEMA private OWNER TO postgres;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon;
GRANT USAGE ON SCHEMA private TO authenticated;
REVOKE CREATE ON SCHEMA public FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA public TO authenticated;

CREATE OR REPLACE FUNCTION private.current_app_role()
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
    SELECT p.role
    FROM public.profiles AS p
    WHERE p.id = (SELECT auth.uid()) AND p.is_active
$$;

CREATE OR REPLACE FUNCTION private.is_active_app_user()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $$ SELECT private.current_app_role() IS NOT NULL $$;

CREATE OR REPLACE FUNCTION private.can_access_current_project(p_project_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
    SELECT CASE private.current_app_role()
        WHEN 'lead_pmo' THEN TRUE
        WHEN 'viewer' THEN TRUE
        WHEN 'pm' THEN EXISTS (
            SELECT 1 FROM public.projects AS p
            WHERE p.id = p_project_id AND p.pm_id = (SELECT auth.uid())
        )
        ELSE FALSE
    END
$$;

CREATE OR REPLACE FUNCTION private.can_access_reporting_project(p_project_id UUID, p_period_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
    SELECT CASE private.current_app_role()
        WHEN 'lead_pmo' THEN TRUE
        WHEN 'viewer' THEN TRUE
        WHEN 'pm' THEN EXISTS (
            SELECT 1 FROM public.weekly_period_projects AS wpp
            WHERE wpp.period_id = p_period_id
              AND wpp.project_id = p_project_id
              AND wpp.assigned_pm_id = (SELECT auth.uid())
        )
        ELSE FALSE
    END
$$;

CREATE OR REPLACE FUNCTION private.can_access_update(p_update_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
    SELECT CASE private.current_app_role()
        WHEN 'lead_pmo' THEN TRUE
        WHEN 'viewer' THEN TRUE
        WHEN 'pm' THEN EXISTS (
            SELECT 1 FROM public.weekly_updates AS wu
            WHERE wu.id = p_update_id
              AND private.can_access_reporting_project(wu.project_id, wu.period_id)
        )
        ELSE FALSE
    END
$$;

-- Private one-transaction capability used only by the reviewed-update correction RPC.
-- It is not an application entity and is inaccessible to API roles.
CREATE TABLE private.review_correction_tokens (
    transaction_id BIGINT NOT NULL,
    backend_pid INTEGER NOT NULL,
    weekly_update_id UUID NOT NULL,
    actor_id UUID NOT NULL,
    PRIMARY KEY (transaction_id, backend_pid, weekly_update_id)
);
ALTER TABLE private.review_correction_tokens OWNER TO postgres;
REVOKE ALL ON TABLE private.review_correction_tokens FROM PUBLIC, anon, authenticated;

-- Administrative first-Lead bootstrap provenance; not a public product table/API.
CREATE TABLE private.initial_lead_bootstrap_log (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    profile_id UUID NOT NULL REFERENCES public.profiles(id),
    database_session_user TEXT NOT NULL,
    change_reference TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT statement_timestamp()
);
ALTER TABLE private.initial_lead_bootstrap_log OWNER TO postgres;
REVOKE ALL ON TABLE private.initial_lead_bootstrap_log FROM PUBLIC, anon, authenticated;
CREATE UNIQUE INDEX initial_lead_bootstrap_log_singleton
    ON private.initial_lead_bootstrap_log ((TRUE));

-- Preserve the one-time bootstrap marker so a later administrator cannot
-- accidentally make the bootstrap path available again by editing its log.
CREATE OR REPLACE FUNCTION private.prevent_initial_lead_bootstrap_log_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
    RAISE EXCEPTION 'initial Lead PMO bootstrap provenance is append-only';
END;
$$;
ALTER FUNCTION private.prevent_initial_lead_bootstrap_log_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_initial_lead_bootstrap_log_mutation() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER initial_lead_bootstrap_log_immutable
BEFORE UPDATE OR DELETE ON private.initial_lead_bootstrap_log
FOR EACH ROW EXECUTE FUNCTION private.prevent_initial_lead_bootstrap_log_mutation();
CREATE TRIGGER initial_lead_bootstrap_log_no_truncate
BEFORE TRUNCATE ON private.initial_lead_bootstrap_log
FOR EACH STATEMENT EXECUTE FUNCTION private.prevent_initial_lead_bootstrap_log_mutation();

CREATE OR REPLACE FUNCTION private.consume_review_correction_token(p_weekly_update_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE v_actor UUID;
BEGIN
    DELETE FROM private.review_correction_tokens AS t
    WHERE t.transaction_id = txid_current()
      AND t.backend_pid = pg_backend_pid()
      AND t.weekly_update_id = p_weekly_update_id
      AND t.actor_id = (SELECT auth.uid())
    RETURNING t.actor_id INTO v_actor;
    RETURN v_actor IS NOT NULL;
END;
$$;

ALTER FUNCTION private.current_app_role() OWNER TO postgres;
ALTER FUNCTION private.is_active_app_user() OWNER TO postgres;
ALTER FUNCTION private.can_access_current_project(UUID) OWNER TO postgres;
ALTER FUNCTION private.can_access_reporting_project(UUID, UUID) OWNER TO postgres;
ALTER FUNCTION private.can_access_update(UUID) OWNER TO postgres;
ALTER FUNCTION private.consume_review_correction_token(UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.current_app_role() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.is_active_app_user() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.can_access_current_project(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.can_access_reporting_project(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.can_access_update(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION private.consume_review_correction_token(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.current_app_role() TO authenticated;
GRANT EXECUTE ON FUNCTION private.is_active_app_user() TO authenticated;
GRANT EXECUTE ON FUNCTION private.can_access_current_project(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION private.can_access_reporting_project(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION private.can_access_update(UUID) TO authenticated;

-- R6: coordinate writers before taking business row locks. Only READ COMMITTED
-- gives subsequent VOLATILE function queries a fresh view after a lock wait.
-- Shared writers may overlap. Profile writes and opening a scope run exclusively.
CREATE OR REPLACE FUNCTION private.lock_mutation(p_role TEXT, p_exclusive BOOLEAN)
RETURNS VOID LANGUAGE plpgsql VOLATILE SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE v_actor UUID := auth.uid(); v_role TEXT;
BEGIN
    IF current_setting('transaction_isolation') IS DISTINCT FROM 'read committed' THEN
        RAISE EXCEPTION 'PMO mutations require READ COMMITTED' USING ERRCODE = '25000';
    END IF;
    -- Reject unauthorized calls before queueing an exclusive lock. This first
    -- lookup never authorizes a write on its own. Re-read and pin the actor below.
    IF p_role IS NULL OR p_exclusive IS NULL OR p_role NOT IN ('bootstrap','lead_pmo','pm','reporting') THEN
        RAISE EXCEPTION 'invalid writer scope' USING ERRCODE = '42501';
    ELSIF p_role = 'bootstrap' THEN
        IF session_user <> 'postgres' OR v_actor IS NOT NULL OR NOT p_exclusive THEN
            RAISE EXCEPTION 'administrative session required' USING ERRCODE = '42501';
        END IF;
    ELSE
        v_role := private.current_app_role();
        IF v_actor IS NULL OR v_role IS NULL OR (v_role IS DISTINCT FROM p_role AND
            (p_role <> 'reporting' OR v_role NOT IN ('pm','lead_pmo'))) THEN
            RAISE EXCEPTION 'active authorized actor required' USING ERRCODE = '42501';
        END IF;
    END IF;
    IF p_exclusive THEN
        PERFORM pg_catalog.pg_advisory_xact_lock(78124019);
    ELSE
        PERFORM pg_catalog.pg_advisory_xact_lock_shared(78124019);
    END IF;
    -- The provisioning AFTER trigger enforces the singleton bootstrap conditions.
    IF p_role = 'bootstrap' AND v_actor IS NULL AND session_user = 'postgres' THEN RETURN; END IF;

    SELECT p.role INTO v_role FROM public.profiles AS p
    WHERE p.id = v_actor AND p.is_active FOR SHARE;
    IF v_role IS NULL OR (v_role IS DISTINCT FROM p_role AND
        (p_role IS DISTINCT FROM 'reporting' OR v_role NOT IN ('pm','lead_pmo'))) THEN
        RAISE EXCEPTION 'active authorized actor required' USING ERRCODE = '42501';
    END IF;
END;
$$;
ALTER FUNCTION private.lock_mutation(TEXT, BOOLEAN) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.lock_mutation(TEXT, BOOLEAN) FROM PUBLIC, anon, authenticated;

-- BEFORE STATEMENT also covers direct DML. RLS and column grants still apply.
CREATE OR REPLACE FUNCTION private.guard_mutation_statement()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog
AS $$
BEGIN
    PERFORM private.lock_mutation(
        CASE WHEN TG_TABLE_NAME = 'profiles' AND TG_OP = 'INSERT' AND auth.uid() IS NULL THEN 'bootstrap'
             WHEN TG_TABLE_NAME = 'weekly_updates' AND TG_OP = 'INSERT' THEN 'pm'
             WHEN TG_TABLE_NAME = 'weekly_updates' THEN 'reporting'
             ELSE 'lead_pmo' END,
        TG_TABLE_NAME = 'profiles');
    RETURN NULL;
END;
$$;
ALTER FUNCTION private.guard_mutation_statement() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.guard_mutation_statement() FROM PUBLIC, anon, authenticated;

CREATE TRIGGER profiles_mutation_lock BEFORE INSERT OR UPDATE OR DELETE ON public.profiles
FOR EACH STATEMENT EXECUTE FUNCTION private.guard_mutation_statement();
CREATE TRIGGER projects_mutation_lock BEFORE INSERT OR UPDATE OR DELETE ON public.projects
FOR EACH STATEMENT EXECUTE FUNCTION private.guard_mutation_statement();
CREATE TRIGGER weekly_periods_mutation_lock BEFORE INSERT OR UPDATE OR DELETE ON public.weekly_periods
FOR EACH STATEMENT EXECUTE FUNCTION private.guard_mutation_statement();
CREATE TRIGGER weekly_period_projects_mutation_lock BEFORE INSERT OR UPDATE OR DELETE ON public.weekly_period_projects
FOR EACH STATEMENT EXECUTE FUNCTION private.guard_mutation_statement();
CREATE TRIGGER weekly_updates_mutation_lock BEFORE INSERT OR UPDATE OR DELETE ON public.weekly_updates
FOR EACH STATEMENT EXECUTE FUNCTION private.guard_mutation_statement();
CREATE TRIGGER pmo_reviews_mutation_lock BEFORE INSERT OR UPDATE OR DELETE ON public.pmo_reviews
FOR EACH STATEMENT EXECUTE FUNCTION private.guard_mutation_statement();
CREATE TRIGGER action_items_mutation_lock BEFORE INSERT OR UPDATE OR DELETE ON public.action_items
FOR EACH STATEMENT EXECUTE FUNCTION private.guard_mutation_statement();
CREATE TRIGGER weekly_priorities_mutation_lock BEFORE INSERT OR UPDATE OR DELETE ON public.weekly_priorities
FOR EACH STATEMENT EXECUTE FUNCTION private.guard_mutation_statement();
CREATE TRIGGER project_documents_mutation_lock BEFORE INSERT OR UPDATE OR DELETE ON public.project_documents
FOR EACH STATEMENT EXECUTE FUNCTION private.guard_mutation_statement();

-- Keep all period date ranges disjoint, including concurrent inserts/updates.
CREATE OR REPLACE FUNCTION public.guard_weekly_period_dates()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
    IF NEW.end_date < NEW.start_date THEN
        RAISE EXCEPTION 'weekly period end_date must be on or after start_date';
    END IF;

    PERFORM pg_catalog.pg_advisory_xact_lock(74201931);
    IF EXISTS (
        SELECT 1 FROM public.weekly_periods AS wp
        WHERE wp.id IS DISTINCT FROM NEW.id
          AND daterange(wp.start_date, wp.end_date, '[]') && daterange(NEW.start_date, NEW.end_date, '[]')
    ) THEN
        RAISE EXCEPTION 'weekly period date ranges may not overlap';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER weekly_periods_guard_dates
BEFORE INSERT OR UPDATE OF start_date, end_date ON public.weekly_periods
FOR EACH ROW EXECUTE FUNCTION public.guard_weekly_period_dates();

-- Role, project assignment, period lifecycle, and historical immutability guards.
CREATE OR REPLACE FUNCTION public.guard_profile_changes()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
    IF TG_OP = 'UPDATE' AND (NEW.role IS DISTINCT FROM OLD.role OR NEW.is_active IS DISTINCT FROM OLD.is_active) THEN
        IF private.current_app_role() IS DISTINCT FROM 'lead_pmo' THEN
            RAISE EXCEPTION 'only lead_pmo may change profile role or activation';
        END IF;
        IF OLD.role = 'lead_pmo' AND OLD.is_active AND
           (NEW.role <> 'lead_pmo' OR NOT NEW.is_active) THEN
            PERFORM pg_catalog.pg_advisory_xact_lock(78124019);
            IF (SELECT count(*) FROM public.profiles AS p
                WHERE p.role = 'lead_pmo' AND p.is_active) <= 1 THEN
                RAISE EXCEPTION 'cannot demote or deactivate the last active lead_pmo';
            END IF;
        END IF;
        -- The exclusive statement lock excludes scope, assignment and report writers.
        IF OLD.role = 'pm' AND (NEW.role <> 'pm' OR (OLD.is_active AND NOT NEW.is_active)) THEN
            IF EXISTS (SELECT 1 FROM public.projects AS p
                       WHERE p.pm_id = OLD.id AND p.phase <> 'discontinue') THEN
                RAISE EXCEPTION 'reassign all active projects before demoting or deactivating a PM';
            END IF;
            IF EXISTS (
                SELECT 1 FROM public.weekly_period_projects AS s
                JOIN public.weekly_periods AS wp ON wp.id = s.period_id
                LEFT JOIN public.weekly_updates AS u
                  ON (u.period_id, u.project_id) = (s.period_id, s.project_id)
                WHERE s.assigned_pm_id = OLD.id AND s.is_required AND wp.status = 'open'
                  AND u.status IS DISTINCT FROM 'reviewed'
            ) THEN
                RAISE EXCEPTION 'PM has unresolved reporting obligations in an open period';
            END IF;
        END IF;
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER profiles_guard_changes
BEFORE INSERT OR UPDATE ON public.profiles
FOR EACH ROW EXECUTE FUNCTION public.guard_profile_changes();

-- Profile provisioning through the Lead PMO policy always records the JWT actor.
CREATE OR REPLACE FUNCTION public.audit_profile_provisioning()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
BEGIN
    IF (SELECT auth.uid()) IS NULL THEN
        IF session_user <> 'postgres'
           OR NEW.role <> 'lead_pmo' OR NOT NEW.is_active THEN
            RAISE EXCEPTION 'administrative bootstrap is allowed only for the first active lead_pmo';
        END IF;
        IF NOT coalesce(current_setting('pmo.bootstrap_change_reference', TRUE) ~ '[^[:space:]]', FALSE) THEN
            RAISE EXCEPTION 'bootstrap requires an administrative change reference';
        END IF;
        -- Serialize all administrative bootstrap attempts before testing either
        -- the active profile count or the durable one-time provenance marker.
        PERFORM pg_catalog.pg_advisory_xact_lock(78124020);
        IF EXISTS (SELECT 1 FROM private.initial_lead_bootstrap_log) THEN
            RAISE EXCEPTION 'initial Lead PMO bootstrap has already been recorded';
        END IF;
        IF (SELECT count(*) FROM public.profiles AS p
            WHERE p.role = 'lead_pmo' AND p.is_active) <> 1 THEN
            RAISE EXCEPTION 'administrative bootstrap must create exactly the first active lead_pmo';
        END IF;
        INSERT INTO private.initial_lead_bootstrap_log
            (profile_id, database_session_user, change_reference)
        VALUES (NEW.id, session_user::TEXT, current_setting('pmo.bootstrap_change_reference'));
        RETURN NEW;
    END IF;
    IF private.current_app_role() IS DISTINCT FROM 'lead_pmo' THEN
        RAISE EXCEPTION 'profile provisioning requires an active Lead PMO actor';
    END IF;
    INSERT INTO public.activity_logs (actor_id, entity_type, entity_id, action, description)
    VALUES (auth.uid(), 'profile', NEW.id, 'profile_created',
            jsonb_build_object('role', NEW.role, 'is_active', NEW.is_active)::TEXT);
    RETURN NEW;
END;
$$;
ALTER FUNCTION public.audit_profile_provisioning() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.audit_profile_provisioning() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER profiles_audit_insert
AFTER INSERT ON public.profiles
FOR EACH ROW EXECUTE FUNCTION public.audit_profile_provisioning();

-- Attribute audit/business rows to the authenticated Lead, never client payload.
CREATE OR REPLACE FUNCTION public.set_created_by_from_auth()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
    IF (SELECT auth.uid()) IS NULL OR private.current_app_role() IS DISTINCT FROM 'lead_pmo' THEN
        RAISE EXCEPTION 'created_by requires an active Lead PMO actor';
    END IF;
    NEW.created_by := (SELECT auth.uid());
    RETURN NEW;
END;
$$;
CREATE TRIGGER weekly_periods_set_created_by
BEFORE INSERT ON public.weekly_periods
FOR EACH ROW EXECUTE FUNCTION public.set_created_by_from_auth();
CREATE TRIGGER weekly_priorities_set_created_by
BEFORE INSERT ON public.weekly_priorities
FOR EACH ROW EXECUTE FUNCTION public.set_created_by_from_auth();
CREATE TRIGGER action_items_set_created_by
BEFORE INSERT ON public.action_items
FOR EACH ROW EXECUTE FUNCTION public.set_created_by_from_auth();
CREATE TRIGGER project_documents_set_created_by
BEFORE INSERT ON public.project_documents
FOR EACH ROW EXECUTE FUNCTION public.set_created_by_from_auth();
REVOKE ALL ON FUNCTION public.set_created_by_from_auth() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.guard_project_changes()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
DECLARE assignee_role TEXT;
BEGIN
    -- Editing other fields on a discontinued project preserves its historical PM.
    IF TG_OP = 'INSERT' OR NEW.phase <> 'discontinue' OR NEW.pm_id IS DISTINCT FROM OLD.pm_id THEN
        SELECT p.role INTO assignee_role FROM public.profiles AS p
        WHERE p.id = NEW.pm_id AND p.is_active FOR SHARE;
        IF assignee_role IS DISTINCT FROM 'pm' THEN
            RAISE EXCEPTION 'project assignee must be an active pm profile';
        END IF;
    END IF;
    IF TG_OP = 'UPDATE' AND NEW.health IS DISTINCT FROM OLD.health
       AND private.current_app_role() IS DISTINCT FROM 'lead_pmo' THEN
        RAISE EXCEPTION 'only lead_pmo may change project health';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER projects_guard_changes
BEFORE INSERT OR UPDATE ON public.projects
FOR EACH ROW EXECUTE FUNCTION public.guard_project_changes();

-- Role/activation changes are RPC-only so the invariant lock is acquired before row updates.
CREATE OR REPLACE FUNCTION public.manage_profile_access(p_profile_id UUID, p_role TEXT, p_is_active BOOLEAN)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE v_old_role TEXT; v_old_active BOOLEAN;
BEGIN
    PERFORM private.lock_mutation('lead_pmo', TRUE);
    IF p_role IS NULL OR p_role NOT IN ('lead_pmo', 'pm', 'viewer') OR p_is_active IS NULL THEN
        RAISE EXCEPTION 'invalid profile access values';
    END IF;
    SELECT p.role, p.is_active INTO v_old_role, v_old_active
    FROM public.profiles AS p WHERE p.id = p_profile_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'profile not found'; END IF;
    IF private.current_app_role() IS DISTINCT FROM 'lead_pmo' THEN RAISE EXCEPTION 'lead_pmo required'; END IF;
    IF (v_old_role, v_old_active) IS NOT DISTINCT FROM (p_role, p_is_active) THEN RETURN; END IF;
    -- guard_profile_changes enforces both invariants under this same exclusive lock.
    UPDATE public.profiles SET role = p_role, is_active = p_is_active WHERE id = p_profile_id;
    INSERT INTO public.activity_logs (actor_id, entity_type, entity_id, action, description)
    VALUES ((SELECT auth.uid()), 'profile', p_profile_id, 'access_changed',
            jsonb_build_object('before', jsonb_build_object('role',v_old_role,'is_active',v_old_active),
                               'after', jsonb_build_object('role',p_role,'is_active',p_is_active))::TEXT);
END;
$$;
ALTER FUNCTION public.manage_profile_access(UUID, TEXT, BOOLEAN) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.manage_profile_access(UUID, TEXT, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.manage_profile_access(UUID, TEXT, BOOLEAN) TO authenticated;

CREATE OR REPLACE FUNCTION public.guard_period_changes()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NEW.status <> 'draft' THEN RAISE EXCEPTION 'new weekly periods must start as draft'; END IF;
        RETURN NEW;
    END IF;
    IF TG_OP = 'DELETE' THEN
        IF OLD.status <> 'draft' THEN RAISE EXCEPTION 'open or closed periods cannot be deleted'; END IF;
        IF EXISTS (SELECT 1 FROM public.weekly_priorities WHERE period_id = OLD.id)
           OR EXISTS (SELECT 1 FROM public.weekly_period_projects WHERE period_id = OLD.id) THEN
            RAISE EXCEPTION 'draft period still has dependencies';
        END IF;
        RETURN OLD;
    END IF;
    IF TG_OP = 'UPDATE' THEN
        IF OLD.status <> 'draft' AND (NEW.period_name, NEW.week_number, NEW.start_date, NEW.end_date,
              NEW.submission_deadline, NEW.created_by) IS DISTINCT FROM
             (OLD.period_name, OLD.week_number, OLD.start_date, OLD.end_date,
              OLD.submission_deadline, OLD.created_by) THEN
            RAISE EXCEPTION 'period details are immutable after opening';
        END IF;
        IF NEW.status IS DISTINCT FROM OLD.status AND NOT
           ((OLD.status = 'draft' AND NEW.status = 'open') OR (OLD.status = 'open' AND NEW.status = 'closed')) THEN
            RAISE EXCEPTION 'invalid weekly period status transition';
        END IF;
        -- The closing RPC holds FOR UPDATE. Report writers must hold FOR SHARE.
        IF OLD.status = 'open' AND NEW.status = 'closed' AND EXISTS (
            SELECT 1 FROM public.weekly_updates AS u
            WHERE u.period_id = OLD.id AND u.status IN ('submitted','revision_required')
        ) THEN
            RAISE EXCEPTION 'period has outstanding submissions';
        END IF;
        IF OLD.status = 'draft' AND NEW.status = 'open' AND (
            EXISTS (
                SELECT 1 FROM public.projects AS p
                WHERE p.phase <> 'discontinue'
                  AND NOT EXISTS (
                      SELECT 1 FROM public.weekly_period_projects AS wpp
                      WHERE wpp.period_id = NEW.id AND wpp.project_id = p.id
                        AND wpp.assigned_pm_id = p.pm_id AND wpp.is_required
                  )
            ) OR EXISTS (
                SELECT 1 FROM public.weekly_period_projects AS wpp
                JOIN public.projects AS p ON p.id = wpp.project_id
                WHERE wpp.period_id = NEW.id AND p.phase = 'discontinue'
            )
        ) THEN
            RAISE EXCEPTION 'period scope must snapshot every active project and assigned PM before opening';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER weekly_periods_guard_changes
BEFORE INSERT OR UPDATE OR DELETE ON public.weekly_periods
FOR EACH ROW EXECUTE FUNCTION public.guard_period_changes();

CREATE OR REPLACE FUNCTION public.prevent_snapshot_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
    RAISE EXCEPTION 'weekly period project snapshots are immutable';
END;
$$;
CREATE TRIGGER weekly_period_projects_immutable
BEFORE UPDATE OR DELETE ON public.weekly_period_projects
FOR EACH ROW EXECUTE FUNCTION public.prevent_snapshot_mutation();

CREATE OR REPLACE FUNCTION public.prevent_review_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
    RAISE EXCEPTION 'PMO review history is append-only';
END;
$$;
CREATE TRIGGER pmo_reviews_immutable
BEFORE UPDATE OR DELETE ON public.pmo_reviews
FOR EACH ROW EXECUTE FUNCTION public.prevent_review_mutation();

CREATE OR REPLACE FUNCTION public.guard_weekly_update_changes()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE v_period_status TEXT;
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NEW.status IS DISTINCT FROM 'draft' OR NEW.pm_id IS DISTINCT FROM auth.uid()
           OR private.current_app_role() IS DISTINCT FROM 'pm' THEN
            RAISE EXCEPTION 'PM may create only own draft updates';
        END IF;
        IF NOT EXISTS (SELECT 1 FROM public.weekly_period_projects AS wpp
                       WHERE wpp.period_id = NEW.period_id AND wpp.project_id = NEW.project_id
                         AND wpp.assigned_pm_id = NEW.pm_id
                         AND wpp.assigned_pm_id = (SELECT auth.uid())) THEN
            RAISE EXCEPTION 'PM must own the period snapshot assignment';
        END IF;
        SELECT wp.status INTO v_period_status FROM public.weekly_periods AS wp
        WHERE wp.id = NEW.period_id FOR SHARE;
        IF v_period_status IS DISTINCT FROM 'open' THEN
            RAISE EXCEPTION 'weekly updates require an open period';
        END IF;
    ELSE
        IF NEW.period_id <> OLD.period_id OR NEW.project_id <> OLD.project_id OR NEW.pm_id <> OLD.pm_id THEN
            RAISE EXCEPTION 'weekly update identity and assignment are immutable';
        END IF;
        IF private.current_app_role() = 'pm' THEN
            IF OLD.status NOT IN ('draft', 'revision_required') THEN
                RAISE EXCEPTION 'PM may edit only draft or revision_required updates';
            END IF;
            SELECT wp.status INTO v_period_status FROM public.weekly_periods AS wp
            WHERE wp.id = OLD.period_id FOR SHARE;
            IF v_period_status IS DISTINCT FROM 'open' THEN
                RAISE EXCEPTION 'PM may mutate updates only while the period is open';
            END IF;
            IF OLD.pm_id IS DISTINCT FROM auth.uid() OR NOT EXISTS (
                SELECT 1 FROM public.weekly_period_projects AS wpp
                WHERE wpp.period_id = OLD.period_id AND wpp.project_id = OLD.project_id
                  AND wpp.assigned_pm_id = OLD.pm_id
            ) THEN
                RAISE EXCEPTION 'PM must own the period snapshot assignment';
            END IF;
        ELSIF private.current_app_role() IS DISTINCT FROM 'lead_pmo'
              OR OLD.status NOT IN ('submitted','reviewed') THEN
            RAISE EXCEPTION 'invalid weekly update actor or state';
        END IF;
        IF OLD.status = 'reviewed' THEN
            IF NEW.status <> 'reviewed' OR NEW.period_id <> OLD.period_id
               OR NEW.project_id <> OLD.project_id OR NEW.pm_id <> OLD.pm_id THEN
                RAISE EXCEPTION 'reviewed update identity and status are locked';
            END IF;
            -- Consume exactly once, independently of Boolean expression evaluation.
            IF NOT private.consume_review_correction_token(OLD.id) THEN
                RAISE EXCEPTION 'reviewed updates may only be corrected through the Lead PMO correction RPC';
            END IF;
        END IF;
        IF NEW.status IS DISTINCT FROM OLD.status AND NOT
           ((OLD.status IN ('draft', 'revision_required') AND NEW.status = 'submitted') OR
            (OLD.status = 'submitted' AND NEW.status IN ('reviewed', 'revision_required'))) THEN
            RAISE EXCEPTION 'invalid weekly update status transition';
        END IF;
        IF NEW.status IS DISTINCT FROM OLD.status AND NEW.status = 'submitted'
           AND (NEW.pm_id IS DISTINCT FROM auth.uid() OR private.current_app_role() IS DISTINCT FROM 'pm') THEN
            RAISE EXCEPTION 'only the assigned PM may submit or resubmit';
        END IF;
        IF NEW.status IS DISTINCT FROM OLD.status AND NEW.status = 'submitted'
           AND NOT EXISTS (SELECT 1 FROM public.weekly_periods AS wp
                           WHERE wp.id = NEW.period_id AND wp.status = 'open') THEN
            RAISE EXCEPTION 'submission requires an open period';
        END IF;
        IF NEW.status IS DISTINCT FROM OLD.status AND NEW.status IN ('reviewed', 'revision_required') THEN
            SELECT wp.status INTO v_period_status FROM public.weekly_periods AS wp
            WHERE wp.id = NEW.period_id FOR SHARE;
            IF private.current_app_role() IS DISTINCT FROM 'lead_pmo' OR v_period_status IS DISTINCT FROM 'open' THEN
                RAISE EXCEPTION 'review requires an active Lead and open period';
            END IF;
        END IF;
    END IF;

    IF NEW.status IN ('submitted', 'reviewed', 'revision_required') AND
       (NOT coalesce(NEW.key_updates ~ '[^[:space:]]', FALSE)
        OR NOT coalesce(NEW.issue_risk ~ '[^[:space:]]', FALSE)
        OR NOT coalesce(NEW.impact ~ '[^[:space:]]', FALSE)) THEN
        RAISE EXCEPTION 'submitted updates require key_updates, issue_risk, and impact';
    END IF;
    IF NEW.status = 'submitted' AND (TG_OP = 'INSERT' OR OLD.status IS DISTINCT FROM 'submitted') THEN
        NEW.submitted_at := now();
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER weekly_updates_guard_changes
BEFORE INSERT OR UPDATE ON public.weekly_updates
FOR EACH ROW EXECUTE FUNCTION public.guard_weekly_update_changes();
ALTER FUNCTION public.guard_weekly_update_changes() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.guard_weekly_update_changes() FROM PUBLIC, anon, authenticated;

-- Updated timestamps
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$ BEGIN NEW.updated_at := now(); RETURN NEW; END $$;
CREATE TRIGGER profiles_set_updated_at BEFORE UPDATE ON public.profiles
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER projects_set_updated_at BEFORE UPDATE ON public.projects
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER weekly_periods_set_updated_at BEFORE UPDATE ON public.weekly_periods
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER weekly_updates_set_updated_at BEFORE UPDATE ON public.weekly_updates
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER action_items_set_updated_at BEFORE UPDATE ON public.action_items
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER weekly_priorities_set_updated_at BEFORE UPDATE ON public.weekly_priorities
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- Audit rows are caller-attributed and immutable, including when inserted by RPCs.
CREATE OR REPLACE FUNCTION public.guard_activity_log_write()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
    IF TG_OP <> 'INSERT' THEN RAISE EXCEPTION 'activity_logs are append-only'; END IF;
    IF (SELECT auth.uid()) IS NULL OR NEW.actor_id IS DISTINCT FROM (SELECT auth.uid()) THEN
        RAISE EXCEPTION 'activity actor must match the authenticated caller';
    END IF;
    NEW.created_at := statement_timestamp();
    RETURN NEW;
END;
$$;
CREATE TRIGGER activity_logs_guard_insert
BEFORE INSERT ON public.activity_logs
FOR EACH ROW EXECUTE FUNCTION public.guard_activity_log_write();
CREATE TRIGGER activity_logs_guard_update_delete
BEFORE UPDATE OR DELETE ON public.activity_logs
FOR EACH ROW EXECUTE FUNCTION public.guard_activity_log_write();
REVOKE ALL ON FUNCTION public.guard_weekly_period_dates() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_profile_changes() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_project_changes() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_period_changes() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.prevent_snapshot_mutation() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.prevent_review_mutation() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_updated_at() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.guard_activity_log_write() FROM PUBLIC, anon, authenticated;

-- Direct business writes: log only approved fields. RPC status changes and document
-- deletion have their own audit event. Never log URLs or arbitrary row contents.
CREATE OR REPLACE FUNCTION private.audit_business_change()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
    v_id UUID;
    v_entity TEXT;
    v_action TEXT;
    v_field TEXT;
    v_fields TEXT[];
    v_before JSONB := '{}'::JSONB;
    v_after JSONB := '{}'::JSONB;
    v_old JSONB;
    v_new JSONB;
BEGIN
    IF private.current_app_role() IS DISTINCT FROM 'lead_pmo' THEN
        RAISE EXCEPTION 'active Lead required for business audit';
    END IF;
    IF TG_OP = 'DELETE' THEN v_id := OLD.id; ELSE v_id := NEW.id; END IF;

    CASE TG_TABLE_NAME
      WHEN 'projects' THEN
        v_entity := 'project';
        v_action := 'project_created';
        v_fields := ARRAY['health','phase','pm_id'];
      WHEN 'weekly_periods' THEN
        v_entity := 'weekly_period';
        v_action := CASE TG_OP WHEN 'INSERT' THEN 'period_created'
                     WHEN 'DELETE' THEN 'draft_deleted' ELSE 'period_updated' END;
        v_fields := ARRAY['period_name','week_number','start_date','end_date','submission_deadline'];
      WHEN 'action_items' THEN
        v_entity := 'action_item';
        v_action := CASE TG_OP WHEN 'INSERT' THEN 'action_item_created' ELSE 'action_item_updated' END;
        v_fields := ARRAY['project_id','weekly_update_id','owner_id','due_date','status','action_description'];
      WHEN 'weekly_priorities' THEN
        v_entity := 'weekly_priority';
        v_action := CASE TG_OP WHEN 'INSERT' THEN 'priority_created' ELSE 'priority_updated' END;
        v_fields := ARRAY['period_id','priority_number','title','description'];
      WHEN 'project_documents' THEN
        v_entity := 'project_document';
        v_action := CASE TG_OP WHEN 'INSERT' THEN 'document_created' ELSE 'document_updated' END;
        v_fields := ARRAY['project_id','document_name','document_type','document_url'];
      ELSE RAISE EXCEPTION 'unsupported audit table';
    END CASE;

    FOREACH v_field IN ARRAY v_fields LOOP
        v_old := CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) -> v_field END;
        v_new := CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) -> v_field END;
        IF TG_OP = 'UPDATE' AND v_old IS NOT DISTINCT FROM v_new THEN CONTINUE; END IF;
        IF TG_TABLE_NAME = 'projects' AND TG_OP = 'UPDATE' THEN
            INSERT INTO public.activity_logs (actor_id,entity_type,entity_id,action,description)
            VALUES (auth.uid(), v_entity, v_id,
                CASE v_field WHEN 'health' THEN 'health_changed' WHEN 'phase' THEN 'phase_changed'
                     ELSE 'pm_reassigned' END,
                jsonb_build_object('field',v_field,'before',v_old,'after',v_new)::TEXT);
        ELSIF v_field IN ('document_url','action_description','description') THEN
            v_after := v_after || jsonb_build_object(v_field || '_changed', TRUE);
        ELSE
            IF TG_OP <> 'INSERT' THEN v_before := v_before || jsonb_build_object(v_field,v_old); END IF;
            IF TG_OP <> 'DELETE' THEN v_after := v_after || jsonb_build_object(v_field,v_new); END IF;
        END IF;
    END LOOP;
    IF v_before <> '{}'::JSONB OR v_after <> '{}'::JSONB THEN
        INSERT INTO public.activity_logs (actor_id,entity_type,entity_id,action,description)
        VALUES (auth.uid(), v_entity, v_id, v_action,
                jsonb_build_object('before',v_before,'after',v_after)::TEXT);
    END IF;
    RETURN NULL;
END;
$$;
ALTER FUNCTION private.audit_business_change() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.audit_business_change() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER projects_business_audit AFTER INSERT OR UPDATE ON public.projects
FOR EACH ROW EXECUTE FUNCTION private.audit_business_change();
CREATE TRIGGER weekly_periods_business_audit AFTER INSERT OR UPDATE OR DELETE ON public.weekly_periods
FOR EACH ROW EXECUTE FUNCTION private.audit_business_change();
CREATE TRIGGER action_items_business_audit AFTER INSERT OR UPDATE ON public.action_items
FOR EACH ROW EXECUTE FUNCTION private.audit_business_change();
CREATE TRIGGER weekly_priorities_business_audit AFTER INSERT OR UPDATE ON public.weekly_priorities
FOR EACH ROW EXECUTE FUNCTION private.audit_business_change();
CREATE TRIGGER project_documents_business_audit AFTER INSERT OR UPDATE ON public.project_documents
FOR EACH ROW EXECUTE FUNCTION private.audit_business_change();

-- Row-level history guards do not intercept TRUNCATE.
CREATE OR REPLACE FUNCTION private.prevent_history_truncate()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = pg_catalog
AS $$
BEGIN
    RAISE EXCEPTION 'PMO history cannot be truncated';
END;
$$;
ALTER FUNCTION private.prevent_history_truncate() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_history_truncate() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER weekly_period_projects_no_truncate BEFORE TRUNCATE ON public.weekly_period_projects
FOR EACH STATEMENT EXECUTE FUNCTION private.prevent_history_truncate();
CREATE TRIGGER weekly_updates_no_truncate BEFORE TRUNCATE ON public.weekly_updates
FOR EACH STATEMENT EXECUTE FUNCTION private.prevent_history_truncate();
CREATE TRIGGER pmo_reviews_no_truncate BEFORE TRUNCATE ON public.pmo_reviews
FOR EACH STATEMENT EXECUTE FUNCTION private.prevent_history_truncate();
CREATE TRIGGER activity_logs_no_truncate BEFORE TRUNCATE ON public.activity_logs
FOR EACH STATEMENT EXECUTE FUNCTION private.prevent_history_truncate();

-- Atomic workflow RPCs. Caller identity and active role are checked explicitly.
CREATE OR REPLACE FUNCTION public.open_weekly_period(p_period_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE v_status TEXT;
BEGIN
    -- Exclusive against project writes, without a table-lock/statement-lock inversion.
    PERFORM private.lock_mutation('lead_pmo', TRUE);
    SELECT wp.status INTO v_status FROM public.weekly_periods AS wp WHERE wp.id = p_period_id FOR UPDATE;
    IF v_status IS DISTINCT FROM 'draft' THEN RAISE EXCEPTION 'only draft periods may be opened'; END IF;
    IF private.current_app_role() IS DISTINCT FROM 'lead_pmo' THEN RAISE EXCEPTION 'lead_pmo required'; END IF;
    INSERT INTO public.weekly_period_projects (period_id, project_id, assigned_pm_id, is_required)
    SELECT p_period_id, p.id, p.pm_id, TRUE FROM public.projects AS p
    WHERE p.phase <> 'discontinue';
    UPDATE public.weekly_periods SET status = 'open' WHERE id = p_period_id;
    INSERT INTO public.activity_logs (actor_id, entity_type, entity_id, action, description)
    VALUES ((SELECT auth.uid()), 'weekly_period', p_period_id, 'opened', 'Reporting scope snapshot created');
END;
$$;

-- Period status is changed to closed only through this audited Lead PMO RPC.
CREATE OR REPLACE FUNCTION public.close_weekly_period(p_period_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE v_status TEXT;
BEGIN
    PERFORM private.lock_mutation('lead_pmo', FALSE);
    SELECT status INTO v_status FROM public.weekly_periods WHERE id = p_period_id FOR UPDATE;
    IF v_status IS DISTINCT FROM 'open' THEN RAISE EXCEPTION 'only open periods may be closed'; END IF;
    IF private.current_app_role() IS DISTINCT FROM 'lead_pmo' THEN RAISE EXCEPTION 'lead_pmo required'; END IF;
    -- guard_period_changes rechecks outstanding work under this period lock.
    UPDATE public.weekly_periods SET status = 'closed' WHERE id = p_period_id;
    INSERT INTO public.activity_logs (actor_id, entity_type, entity_id, action, description)
    VALUES ((SELECT auth.uid()), 'weekly_period', p_period_id, 'closed', 'Reporting period closed');
END;
$$;

CREATE OR REPLACE FUNCTION public.add_project_to_open_period(
    p_period_id UUID, p_project_id UUID, p_added_reason TEXT
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE v_status TEXT; v_pm_id UUID; v_phase TEXT; v_snapshot_id UUID;
BEGIN
    PERFORM private.lock_mutation('lead_pmo', FALSE);
    IF NOT coalesce(p_added_reason ~ '[^[:space:]]', FALSE) THEN RAISE EXCEPTION 'added_reason is required'; END IF;
    SELECT status INTO v_status FROM public.weekly_periods WHERE id = p_period_id FOR UPDATE;
    IF v_status IS DISTINCT FROM 'open' THEN RAISE EXCEPTION 'period must be open'; END IF;
    SELECT pm_id, phase INTO v_pm_id, v_phase FROM public.projects WHERE id = p_project_id FOR UPDATE;
    IF private.current_app_role() IS DISTINCT FROM 'lead_pmo' THEN RAISE EXCEPTION 'lead_pmo required'; END IF;
    IF v_pm_id IS NULL OR v_phase IS NULL THEN RAISE EXCEPTION 'project not found'; END IF;
    IF v_phase = 'discontinue' THEN RAISE EXCEPTION 'discontinued projects cannot enter reporting scope'; END IF;
    INSERT INTO public.weekly_period_projects (period_id, project_id, assigned_pm_id, is_required, added_reason)
    VALUES (p_period_id, p_project_id, v_pm_id, TRUE, p_added_reason)
    RETURNING id INTO v_snapshot_id;
    INSERT INTO public.activity_logs (actor_id, entity_type, entity_id, action, description)
    VALUES (auth.uid(), 'weekly_period_project', v_snapshot_id, 'added_to_scope',
            jsonb_build_object('period_id',p_period_id,'project_id',p_project_id,
                               'assigned_pm_id',v_pm_id,'reason',p_added_reason)::TEXT);
END;
$$;

-- The caller holds the weekly update row lock. Only full R6 versions count.
-- A legacy submission cannot be reconstructed from a later edited draft.
CREATE OR REPLACE FUNCTION private.record_report_version(
    p_update public.weekly_updates, p_action TEXT,
    p_review_id UUID DEFAULT NULL, p_reason TEXT DEFAULT NULL,
    p_previous public.weekly_updates DEFAULT NULL
) RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE v_version BIGINT; v_before JSONB; v_after JSONB;
BEGIN
    SELECT (h.payload->>'version')::BIGINT, h.payload->'after'
    INTO v_version, v_before
    FROM (
        SELECT CASE WHEN a.description IS JSON OBJECT THEN a.description::JSONB END AS payload
        FROM public.activity_logs AS a
        WHERE a.entity_type = 'weekly_update' AND a.entity_id = p_update.id
          AND a.action IN ('submitted','resubmitted','corrected_reviewed_update')
    ) AS h
    WHERE h.payload->>'format' = 'report_v1'
    ORDER BY (h.payload->>'version')::BIGINT DESC LIMIT 1;

    IF p_action = 'corrected_reviewed_update' THEN
        v_before := jsonb_build_object('reporting_date',p_previous.reporting_date,
            'key_updates',p_previous.key_updates,'issue_risk',p_previous.issue_risk,
            'impact',p_previous.impact,'status',p_previous.status,'submitted_at',p_previous.submitted_at);
    END IF;
    v_after := jsonb_build_object('reporting_date',p_update.reporting_date,
        'key_updates',p_update.key_updates,'issue_risk',p_update.issue_risk,
        'impact',p_update.impact,'status',p_update.status,'submitted_at',p_update.submitted_at);
    INSERT INTO public.activity_logs (actor_id,entity_type,entity_id,action,description)
    VALUES (auth.uid(), 'weekly_update', p_update.id, p_action,
        jsonb_build_object('format','report_v1','version',coalesce(v_version,0)+1,
            'period_id',p_update.period_id,'project_id',p_update.project_id,'pm_id',p_update.pm_id,
            'before',v_before,'after',v_after,'review_id',p_review_id,'reason',p_reason)::TEXT);
END;
$$;
ALTER FUNCTION private.record_report_version(public.weekly_updates,TEXT,UUID,TEXT,public.weekly_updates) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.record_report_version(public.weekly_updates,TEXT,UUID,TEXT,public.weekly_updates)
    FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.submit_weekly_update(p_weekly_update_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE v_update public.weekly_updates; v_action TEXT; v_period TEXT;
BEGIN
    PERFORM private.lock_mutation('pm', FALSE);
    -- Identity is immutable. Lock period before locking the mutable report.
    SELECT wp.status INTO v_period FROM public.weekly_periods AS wp
    JOIN public.weekly_updates AS u ON u.period_id = wp.id
    WHERE u.id = p_weekly_update_id AND u.pm_id = auth.uid() FOR SHARE OF wp;
    IF v_period IS DISTINCT FROM 'open' THEN RAISE EXCEPTION 'own update in open period required'; END IF;
    SELECT * INTO v_update FROM public.weekly_updates WHERE id = p_weekly_update_id FOR UPDATE;
    IF NOT FOUND OR private.current_app_role() IS DISTINCT FROM 'pm'
       OR v_update.pm_id IS DISTINCT FROM auth.uid()
       OR v_update.status NOT IN ('draft','revision_required')
       OR private.can_access_reporting_project(v_update.project_id,v_update.period_id) IS NOT TRUE THEN
        RAISE EXCEPTION 'update is not owned by caller or is not submittable';
    END IF;
    v_action := CASE v_update.status WHEN 'draft' THEN 'submitted' ELSE 'resubmitted' END;
    UPDATE public.weekly_updates SET status = 'submitted' WHERE id = p_weekly_update_id
    RETURNING * INTO STRICT v_update;
    PERFORM private.record_report_version(v_update, v_action);
END;
$$;

CREATE OR REPLACE FUNCTION public.review_weekly_update(
    p_weekly_update_id UUID, p_review_status TEXT, p_review_notes TEXT DEFAULT NULL
) RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE v_status TEXT; v_review_id UUID; v_period TEXT;
BEGIN
    PERFORM private.lock_mutation('lead_pmo', FALSE);
    SELECT wp.status INTO v_period FROM public.weekly_periods AS wp
    JOIN public.weekly_updates AS u ON u.period_id = wp.id
    WHERE u.id = p_weekly_update_id FOR SHARE OF wp;
    IF v_period IS DISTINCT FROM 'open' THEN RAISE EXCEPTION 'review requires open period'; END IF;
    IF p_review_status IS NULL OR p_review_status NOT IN ('reviewed', 'revision_required') THEN
        RAISE EXCEPTION 'invalid review status';
    END IF;
    SELECT status INTO v_status FROM public.weekly_updates WHERE id = p_weekly_update_id FOR UPDATE;
    IF private.current_app_role() IS DISTINCT FROM 'lead_pmo' THEN RAISE EXCEPTION 'lead_pmo required'; END IF;
    IF v_status IS DISTINCT FROM 'submitted' THEN RAISE EXCEPTION 'only submitted updates may be reviewed'; END IF;
    INSERT INTO public.pmo_reviews (weekly_update_id, reviewer_id, review_status, review_notes)
    VALUES (p_weekly_update_id, (SELECT auth.uid()), p_review_status, p_review_notes)
    RETURNING id INTO v_review_id;
    UPDATE public.weekly_updates SET status = p_review_status WHERE id = p_weekly_update_id;
    INSERT INTO public.activity_logs (actor_id, entity_type, entity_id, action, description)
    VALUES (auth.uid(), 'weekly_update', p_weekly_update_id, p_review_status,
            jsonb_build_object('review_id',v_review_id,'before','submitted','after',p_review_status)::TEXT);
    RETURN v_review_id;
END;
$$;

-- Lead PMO correction preserves Reviewed status and appends a new review/audit event.
CREATE OR REPLACE FUNCTION public.correct_reviewed_weekly_update(
    p_weekly_update_id UUID,
    p_reporting_date DATE,
    p_key_updates TEXT,
    p_issue_risk TEXT,
    p_impact TEXT,
    p_correction_notes TEXT DEFAULT NULL
) RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE v_review_id UUID; v_old public.weekly_updates; v_new public.weekly_updates;
BEGIN
    PERFORM private.lock_mutation('lead_pmo', FALSE);
    IF p_reporting_date IS NULL OR NOT coalesce(p_key_updates ~ '[^[:space:]]', FALSE)
       OR NOT coalesce(p_issue_risk ~ '[^[:space:]]', FALSE)
       OR NOT coalesce(p_impact ~ '[^[:space:]]', FALSE)
       OR NOT coalesce(p_correction_notes ~ '[^[:space:]]', FALSE) THEN
        RAISE EXCEPTION 'correction requires complete report and reason';
    END IF;
    SELECT * INTO v_old FROM public.weekly_updates WHERE id = p_weekly_update_id FOR UPDATE;
    IF private.current_app_role() IS DISTINCT FROM 'lead_pmo' THEN RAISE EXCEPTION 'lead_pmo required'; END IF;
    IF v_old.status IS DISTINCT FROM 'reviewed' THEN
        RAISE EXCEPTION 'only reviewed updates may use the correction workflow';
    END IF;
    IF (v_old.reporting_date,v_old.key_updates,v_old.issue_risk,v_old.impact)
       IS NOT DISTINCT FROM (p_reporting_date,p_key_updates,p_issue_risk,p_impact) THEN
        RAISE EXCEPTION 'correction must change the report';
    END IF;

    INSERT INTO private.review_correction_tokens
        (transaction_id, backend_pid, weekly_update_id, actor_id)
    VALUES (txid_current(), pg_backend_pid(), p_weekly_update_id, (SELECT auth.uid()));

    UPDATE public.weekly_updates
    SET reporting_date = p_reporting_date,
        key_updates = p_key_updates,
        issue_risk = p_issue_risk,
        impact = p_impact
    WHERE id = p_weekly_update_id RETURNING * INTO STRICT v_new;
    IF EXISTS (SELECT 1 FROM private.review_correction_tokens
               WHERE transaction_id = txid_current() AND backend_pid = pg_backend_pid()
                 AND weekly_update_id = p_weekly_update_id) THEN
        RAISE EXCEPTION 'unconsumed correction token';
    END IF;

    INSERT INTO public.pmo_reviews (weekly_update_id, reviewer_id, review_status, review_notes)
    VALUES (p_weekly_update_id, (SELECT auth.uid()), 'reviewed', p_correction_notes)
    RETURNING id INTO v_review_id;
    PERFORM private.record_report_version(v_new, 'corrected_reviewed_update',
                                          v_review_id, p_correction_notes, v_old);
    RETURN v_review_id;
END;
$$;

-- Document deletion is Lead PMO-only and always leaves an audit event.
CREATE OR REPLACE FUNCTION public.delete_project_document(p_document_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE v_project_id UUID; v_name TEXT;
BEGIN
    PERFORM private.lock_mutation('lead_pmo', FALSE);
    SELECT project_id, document_name INTO v_project_id, v_name
    FROM public.project_documents WHERE id = p_document_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'project document not found'; END IF;
    IF private.current_app_role() IS DISTINCT FROM 'lead_pmo' THEN RAISE EXCEPTION 'lead_pmo required'; END IF;
    DELETE FROM public.project_documents WHERE id = p_document_id;
    INSERT INTO public.activity_logs (actor_id, entity_type, entity_id, action, description)
    VALUES (auth.uid(), 'project_document', p_document_id, 'deleted',
            jsonb_build_object('project_id',v_project_id,'name',v_name)::TEXT);
END;
$$;

REVOKE ALL ON FUNCTION public.open_weekly_period(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.close_weekly_period(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.add_project_to_open_period(UUID, UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.submit_weekly_update(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.review_weekly_update(UUID, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.correct_reviewed_weekly_update(UUID, DATE, TEXT, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.delete_project_document(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.open_weekly_period(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.close_weekly_period(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.add_project_to_open_period(UUID, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.submit_weekly_update(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.review_weekly_update(UUID, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.correct_reviewed_weekly_update(UUID, DATE, TEXT, TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_project_document(UUID) TO authenticated;

-- SECURITY DEFINER ownership is explicitly the trusted Supabase postgres owner.
ALTER FUNCTION public.open_weekly_period(UUID) OWNER TO postgres;
ALTER FUNCTION public.close_weekly_period(UUID) OWNER TO postgres;
ALTER FUNCTION public.add_project_to_open_period(UUID, UUID, TEXT) OWNER TO postgres;
ALTER FUNCTION public.submit_weekly_update(UUID) OWNER TO postgres;
ALTER FUNCTION public.review_weekly_update(UUID, TEXT, TEXT) OWNER TO postgres;
ALTER FUNCTION public.correct_reviewed_weekly_update(UUID, DATE, TEXT, TEXT, TEXT, TEXT) OWNER TO postgres;
ALTER FUNCTION public.delete_project_document(UUID) OWNER TO postgres;

-- Snapshot controls scope. Names and health are current metadata, never historical values.
CREATE OR REPLACE FUNCTION public.get_reporting_project_metadata(p_period_id UUID)
RETURNS TABLE(period_id UUID, project_id UUID, project_code TEXT, project_name TEXT,
              health TEXT, assigned_pm_id UUID)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE v_role TEXT := private.current_app_role();
BEGIN
    IF v_role IS NULL OR v_role NOT IN ('lead_pmo','pm','viewer') OR auth.uid() IS NULL THEN
        RAISE EXCEPTION 'active reporting user required' USING ERRCODE = '42501';
    END IF;
    RETURN QUERY
        SELECT s.period_id,s.project_id,p.project_code,p.project_name,p.health,s.assigned_pm_id
        FROM public.weekly_period_projects AS s JOIN public.projects AS p ON p.id = s.project_id
        WHERE s.period_id = p_period_id
          AND (v_role IN ('lead_pmo','viewer') OR s.assigned_pm_id = auth.uid());
END;
$$;
ALTER FUNCTION public.get_reporting_project_metadata(UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_reporting_project_metadata(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_reporting_project_metadata(UUID) TO authenticated;

-- RLS on every client-accessible table.
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.projects ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.weekly_periods ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.weekly_period_projects ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.weekly_updates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pmo_reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.action_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.weekly_priorities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.activity_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.project_documents ENABLE ROW LEVEL SECURITY;

CREATE POLICY profiles_read_active_scope ON public.profiles FOR SELECT TO authenticated
USING (private.is_active_app_user() AND (is_active OR private.current_app_role() = 'lead_pmo'));
CREATE POLICY profiles_lead_manage ON public.profiles FOR ALL TO authenticated
USING (private.current_app_role() = 'lead_pmo') WITH CHECK (private.current_app_role() = 'lead_pmo');

CREATE POLICY projects_read_scope ON public.projects FOR SELECT TO authenticated
USING (private.is_active_app_user() AND private.can_access_current_project(id));
CREATE POLICY projects_lead_manage ON public.projects FOR ALL TO authenticated
USING (private.current_app_role() = 'lead_pmo') WITH CHECK (private.current_app_role() = 'lead_pmo');

CREATE POLICY weekly_periods_read_scope ON public.weekly_periods FOR SELECT TO authenticated
USING (private.is_active_app_user() AND (
    private.current_app_role() IN ('lead_pmo', 'viewer') OR EXISTS (
        SELECT 1 FROM public.weekly_period_projects AS wpp
        WHERE wpp.period_id = weekly_periods.id AND wpp.assigned_pm_id = (SELECT auth.uid())
    )
));
CREATE POLICY weekly_periods_lead_manage ON public.weekly_periods FOR ALL TO authenticated
USING (private.current_app_role() = 'lead_pmo') WITH CHECK (private.current_app_role() = 'lead_pmo');

CREATE POLICY weekly_period_projects_read_scope ON public.weekly_period_projects FOR SELECT TO authenticated
USING (private.is_active_app_user() AND (
    private.current_app_role() IN ('lead_pmo', 'viewer') OR assigned_pm_id = (SELECT auth.uid())
));

CREATE POLICY weekly_updates_read_scope ON public.weekly_updates FOR SELECT TO authenticated
-- Check the proposed row directly, including INSERT ... RETURNING visibility.
USING (private.is_active_app_user() AND private.can_access_reporting_project(
    weekly_updates.project_id, weekly_updates.period_id));
CREATE POLICY weekly_updates_pm_insert ON public.weekly_updates FOR INSERT TO authenticated
WITH CHECK (private.current_app_role() = 'pm' AND pm_id = (SELECT auth.uid()) AND status = 'draft'
    AND private.can_access_reporting_project(project_id, period_id)
    AND EXISTS (SELECT 1 FROM public.weekly_periods AS wp
                WHERE wp.id = period_id AND wp.status = 'open'));
CREATE POLICY weekly_updates_pm_update ON public.weekly_updates FOR UPDATE TO authenticated
USING (private.current_app_role() = 'pm' AND pm_id = (SELECT auth.uid())
    AND status IN ('draft', 'revision_required')
    AND private.can_access_reporting_project(project_id, period_id)
    AND EXISTS (SELECT 1 FROM public.weekly_periods AS wp
                WHERE wp.id = period_id AND wp.status = 'open'))
WITH CHECK (private.current_app_role() = 'pm' AND pm_id = (SELECT auth.uid())
    AND status IN ('draft', 'revision_required')
    AND private.can_access_reporting_project(project_id, period_id)
    AND EXISTS (SELECT 1 FROM public.weekly_periods AS wp
                WHERE wp.id = period_id AND wp.status = 'open'));
CREATE POLICY pmo_reviews_read_scope ON public.pmo_reviews FOR SELECT TO authenticated
USING (private.is_active_app_user() AND private.can_access_update(weekly_update_id));
CREATE POLICY action_items_read_scope ON public.action_items FOR SELECT TO authenticated
USING (private.is_active_app_user() AND private.can_access_current_project(project_id));
CREATE POLICY action_items_lead_manage ON public.action_items FOR ALL TO authenticated
USING (private.current_app_role() = 'lead_pmo') WITH CHECK (private.current_app_role() = 'lead_pmo');

CREATE POLICY weekly_priorities_read_scope ON public.weekly_priorities FOR SELECT TO authenticated
USING (private.is_active_app_user());
CREATE POLICY weekly_priorities_lead_manage ON public.weekly_priorities FOR ALL TO authenticated
USING (private.current_app_role() = 'lead_pmo') WITH CHECK (private.current_app_role() = 'lead_pmo');

CREATE POLICY activity_logs_lead_read ON public.activity_logs FOR SELECT TO authenticated
USING (private.current_app_role() = 'lead_pmo');

CREATE POLICY project_documents_read_scope ON public.project_documents FOR SELECT TO authenticated
USING (private.is_active_app_user() AND private.can_access_current_project(project_id));
CREATE POLICY project_documents_lead_manage ON public.project_documents FOR ALL TO authenticated
USING (private.current_app_role() = 'lead_pmo') WITH CHECK (private.current_app_role() = 'lead_pmo');

-- Explicit least-privilege table grants. RLS remains the row/role boundary.
REVOKE ALL ON TABLE public.profiles, public.projects, public.weekly_periods,
    public.weekly_period_projects, public.weekly_updates, public.pmo_reviews,
    public.action_items, public.weekly_priorities, public.activity_logs,
    public.project_documents FROM PUBLIC, anon, authenticated;

GRANT SELECT, INSERT ON public.profiles TO authenticated;
GRANT UPDATE (full_name, email) ON public.profiles TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.projects TO authenticated;
GRANT SELECT, DELETE ON public.weekly_periods TO authenticated;
GRANT INSERT (period_name, week_number, start_date, end_date, submission_deadline)
    ON public.weekly_periods TO authenticated;
GRANT UPDATE (period_name, week_number, start_date, end_date, submission_deadline)
    ON public.weekly_periods TO authenticated;
GRANT SELECT ON public.weekly_period_projects TO authenticated;
GRANT SELECT ON public.weekly_updates TO authenticated;
GRANT INSERT (period_id, project_id, pm_id, reporting_date, key_updates, issue_risk, impact)
    ON public.weekly_updates TO authenticated;
GRANT UPDATE (reporting_date, key_updates, issue_risk, impact) ON public.weekly_updates TO authenticated;
GRANT SELECT ON public.pmo_reviews TO authenticated;
GRANT SELECT ON public.action_items TO authenticated;
GRANT INSERT (weekly_update_id, project_id, action_description, owner_id, due_date)
    ON public.action_items TO authenticated;
GRANT UPDATE (action_description, owner_id, due_date, status) ON public.action_items TO authenticated;
GRANT SELECT ON public.weekly_priorities TO authenticated;
GRANT INSERT (period_id, priority_number, title, description)
    ON public.weekly_priorities TO authenticated;
GRANT UPDATE (priority_number, title, description) ON public.weekly_priorities TO authenticated;
GRANT SELECT ON public.activity_logs TO authenticated;
GRANT SELECT ON public.project_documents TO authenticated;
GRANT INSERT (project_id, document_name, document_type, document_url)
    ON public.project_documents TO authenticated;
GRANT UPDATE (document_name, document_type, document_url) ON public.project_documents TO authenticated;

-- Schema-local defaults only. Global or inherited grants require a separate ACL audit.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
    REVOKE ALL ON TABLES FROM PUBLIC, anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
    REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA private
    REVOKE ALL ON TABLES FROM PUBLIC, anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA private
    REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon;
