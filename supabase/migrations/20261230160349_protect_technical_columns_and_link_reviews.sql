-- PMO Tracker R7. Apply atomically after 20261229125525 as postgres.
-- SQL privileges gate the payload. R6 policies and triggers still gate the actor and row.
REVOKE INSERT, UPDATE ON TABLE public.projects FROM authenticated;
GRANT INSERT (project_code, project_name, client, segment, pm_id, ae_name,
              health, phase, jira_url, executive_summary_url)
    ON public.projects TO authenticated;
GRANT UPDATE (project_code, project_name, client, segment, pm_id, ae_name,
              health, phase, jira_url, executive_summary_url)
    ON public.projects TO authenticated;

-- Auth supplies the UUID. Lead provisioning may set initial access, never the clocks.
REVOKE INSERT ON TABLE public.profiles FROM authenticated;
GRANT INSERT (id, full_name, email, role, is_active) ON public.profiles TO authenticated;

-- Check both effective grants (including PUBLIC and inheritance) and SET ROLE paths.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM pg_catalog.pg_roles AS target
        CROSS JOIN (VALUES ('public.projects', 'id'),
                           ('public.projects', 'created_at'),
                           ('public.projects', 'updated_at'),
                           ('public.profiles', 'created_at'),
                           ('public.profiles', 'updated_at')) AS c(rel, col)
        WHERE (pg_catalog.pg_has_role('authenticated', target.oid, 'SET')
               OR pg_catalog.pg_has_role('anon', target.oid, 'SET'))
          AND pg_catalog.has_column_privilege(target.oid, c.rel, c.col::name, 'INSERT, UPDATE')
    ) THEN
        RAISE EXCEPTION 'R7 technical columns still writable through effective privileges';
    END IF;
END;
$$;

-- Internal to the existing definer workflows. The caller holds the report row lock.
-- Only a complete, unique version sequence can identify the head. Never order by clock.
CREATE FUNCTION private.proven_report_version(p_report public.weekly_updates)
RETURNS BIGINT
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog
AS $$
DECLARE
    v_version BIGINT;
    v_after JSONB;
BEGIN
    WITH events AS (
        SELECT a.action, a.actor_id,
               CASE WHEN a.description IS JSON OBJECT WITH UNIQUE KEYS
                    THEN a.description::jsonb END AS payload
        FROM public.activity_logs AS a
        WHERE a.entity_type = 'weekly_update' AND a.entity_id = p_report.id
          AND a.action IN ('submitted', 'resubmitted', 'corrected_reviewed_update')
    ), versions AS (
        SELECT e.*,
               CASE WHEN e.payload->>'format' = 'report_v1'
                         AND jsonb_typeof(e.payload->'version') = 'number'
                         AND e.payload->>'version' ~ '^[1-9][0-9]*$'
                    THEN (e.payload->>'version')::bigint END AS n
        FROM events AS e
    ), head AS (
        SELECT max(n) AS n FROM versions
        HAVING min(n) = 1 AND max(n) = count(*) AND count(DISTINCT n) = count(*)
    )
    SELECT v.n, v.payload->'after' INTO v_version, v_after
    FROM versions AS v JOIN head AS h USING (n)
    WHERE v.payload->>'period_id' = p_report.period_id::text
      AND v.payload->>'project_id' = p_report.project_id::text
      AND v.payload->>'pm_id' = p_report.pm_id::text
      AND (
          (v.action = CASE WHEN v.n = 1 THEN 'submitted' ELSE 'resubmitted' END
           AND v.actor_id = p_report.pm_id
           -- A missing resubmission must not reuse an already rejected version,
           -- even if the text and transaction timestamp are identical.
           AND v.n = 1 + (SELECT count(*) FROM public.pmo_reviews AS r
                          WHERE r.weekly_update_id = p_report.id
                            AND r.review_status = 'revision_required')
           AND v.payload#>>'{after,status}' = 'submitted'
           AND p_report.status IN ('submitted', 'reviewed'))
          OR
          (v.action = 'corrected_reviewed_update' AND p_report.status = 'reviewed'
           AND v.payload#>>'{after,status}' = 'reviewed'
           AND EXISTS (
               SELECT FROM public.pmo_reviews AS r
               WHERE r.weekly_update_id = p_report.id AND r.reviewer_id = v.actor_id
                 AND r.id::text = v.payload->>'review_id' AND r.review_status = 'reviewed'
           ))
      );

    -- Compare the actual submission instant across session time zones. A review
    -- changes status but leaves the submitted content and submitted_at intact.
    IF v_version IS NULL OR p_report.submitted_at IS NULL
       OR (v_after->>'submitted_at')::timestamptz IS DISTINCT FROM p_report.submitted_at
       OR v_after->>'reporting_date' IS DISTINCT FROM to_char(p_report.reporting_date, 'YYYY-MM-DD')
       OR v_after->'key_updates' IS DISTINCT FROM to_jsonb(p_report.key_updates)
       OR v_after->'issue_risk' IS DISTINCT FROM to_jsonb(p_report.issue_risk)
       OR v_after->'impact' IS DISTINCT FROM to_jsonb(p_report.impact) THEN
        RAISE EXCEPTION 'cannot prove report version';
    END IF;
    RETURN v_version;
END;
$$;
ALTER FUNCTION private.proven_report_version(public.weekly_updates) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.proven_report_version(public.weekly_updates)
    FROM PUBLIC, anon, authenticated, service_role;

-- CREATE OR REPLACE retains the R6 signatures, ownership and EXECUTE ACLs.
-- Both ordinary decisions reference the exact submission under review.
CREATE OR REPLACE FUNCTION public.review_weekly_update(
    p_weekly_update_id UUID, p_review_status TEXT, p_review_notes TEXT DEFAULT NULL
) RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
    v_update public.weekly_updates;
    v_version BIGINT;
    v_review_id UUID;
    v_period TEXT;
BEGIN
    PERFORM private.lock_mutation('lead_pmo', FALSE);
    SELECT wp.status INTO v_period FROM public.weekly_periods AS wp
    JOIN public.weekly_updates AS u ON u.period_id = wp.id
    WHERE u.id = p_weekly_update_id FOR SHARE OF wp;
    IF v_period IS DISTINCT FROM 'open' THEN RAISE EXCEPTION 'review requires open period'; END IF;
    IF p_review_status IS NULL OR p_review_status NOT IN ('reviewed', 'revision_required') THEN
        RAISE EXCEPTION 'invalid review status';
    END IF;
    SELECT * INTO v_update FROM public.weekly_updates WHERE id = p_weekly_update_id FOR UPDATE;
    IF private.current_app_role() IS DISTINCT FROM 'lead_pmo' THEN RAISE EXCEPTION 'lead_pmo required'; END IF;
    IF v_update.status IS DISTINCT FROM 'submitted' THEN RAISE EXCEPTION 'only submitted updates may be reviewed'; END IF;
    v_version := private.proven_report_version(v_update);
    INSERT INTO public.pmo_reviews (weekly_update_id, reviewer_id, review_status, review_notes)
    VALUES (p_weekly_update_id, (SELECT auth.uid()), p_review_status, p_review_notes)
    RETURNING id INTO v_review_id;
    UPDATE public.weekly_updates SET status = p_review_status WHERE id = p_weekly_update_id;
    INSERT INTO public.activity_logs (actor_id, entity_type, entity_id, action, description)
    VALUES (auth.uid(), 'weekly_update', p_weekly_update_id, p_review_status,
            jsonb_build_object('review_id', v_review_id, 'report_version', v_version,
                               'before', 'submitted', 'after', p_review_status)::text);
    RETURN v_review_id;
END;
$$;

-- Preserve report_v1.version as the result version. Add an explicit source for corrections.
CREATE OR REPLACE FUNCTION private.record_report_version(
    p_update public.weekly_updates, p_action TEXT,
    p_review_id UUID DEFAULT NULL, p_reason TEXT DEFAULT NULL,
    p_previous public.weekly_updates DEFAULT NULL
) RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE v_version BIGINT; v_before JSONB; v_after JSONB;
BEGIN
    IF p_action = 'corrected_reviewed_update' THEN
        -- The correction RPC passes its locked pre-image. Any error rolls back
        -- the update, token consumption, review and audit together.
        IF p_previous.id IS DISTINCT FROM p_update.id OR p_review_id IS NULL THEN
            RAISE EXCEPTION 'cannot prove report version';
        END IF;
        v_version := private.proven_report_version(p_previous);
        -- The new review already exists in this transaction. Each earlier
        -- submission or correction of a reviewed report has one decision.
        -- A missing correction event must not silently reuse an older image.
        IF v_version <> (SELECT count(*) FROM public.pmo_reviews AS r
                         WHERE r.weekly_update_id = p_update.id AND r.id <> p_review_id) THEN
            RAISE EXCEPTION 'cannot prove report version';
        END IF;
        v_before := jsonb_build_object('reporting_date',p_previous.reporting_date,
            'key_updates',p_previous.key_updates,'issue_risk',p_previous.issue_risk,
            'impact',p_previous.impact,'status',p_previous.status,'submitted_at',p_previous.submitted_at);
    ELSE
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
    END IF;
    v_after := jsonb_build_object('reporting_date',p_update.reporting_date,
        'key_updates',p_update.key_updates,'issue_risk',p_update.issue_risk,
        'impact',p_update.impact,'status',p_update.status,'submitted_at',p_update.submitted_at);
    INSERT INTO public.activity_logs (actor_id,entity_type,entity_id,action,description)
    VALUES (auth.uid(), 'weekly_update', p_update.id, p_action,
        (jsonb_build_object('format','report_v1','version',coalesce(v_version,0)+1,
            'period_id',p_update.period_id,'project_id',p_update.project_id,'pm_id',p_update.pm_id,
            'before',v_before,'after',v_after,'review_id',p_review_id,'reason',p_reason)
        || CASE WHEN p_action = 'corrected_reviewed_update'
                THEN jsonb_build_object('previous_report_version', v_version)
                ELSE '{}'::jsonb END)::text);
END;
$$;
