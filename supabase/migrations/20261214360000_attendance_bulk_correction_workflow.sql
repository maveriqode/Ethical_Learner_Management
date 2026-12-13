-- Phase 1S: roster-based attendance marking and reviewed post-lock corrections.

CREATE TABLE public.attendance_correction_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  session_id uuid NOT NULL,
  batch_id uuid NOT NULL,
  attendance_record_id uuid NOT NULL REFERENCES public.attendance_records(id) ON DELETE RESTRICT,
  student_profile_id uuid NOT NULL,
  previous_status text NOT NULL CHECK (previous_status IN ('present','absent','late','excused')),
  requested_status text NOT NULL CHECK (requested_status IN ('present','absent','late','excused')),
  previous_note text CHECK (previous_note IS NULL OR length(previous_note)<=1000),
  requested_note text CHECK (requested_note IS NULL OR length(requested_note)<=1000),
  reason_code text NOT NULL CHECK (reason_code ~ '^[a-z0-9_]{1,64}$'),
  status text NOT NULL DEFAULT 'requested' CHECK (status IN ('requested','approved','rejected')),
  requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  reviewed_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  decision_reason_code text CHECK (decision_reason_code IS NULL OR decision_reason_code ~ '^[a-z0-9_]{1,64}$'),
  requested_at timestamptz NOT NULL DEFAULT now(),
  reviewed_at timestamptz,
  CONSTRAINT attendance_correction_session_fkey
    FOREIGN KEY (session_id,institution_id,branch_id)
    REFERENCES public.attendance_sessions(id,institution_id,branch_id) ON DELETE RESTRICT,
  CONSTRAINT attendance_correction_batch_fkey
    FOREIGN KEY (batch_id,institution_id,branch_id)
    REFERENCES public.batches(id,institution_id,branch_id) ON DELETE RESTRICT,
  CONSTRAINT attendance_correction_student_fkey
    FOREIGN KEY (student_profile_id,institution_id)
    REFERENCES public.student_profiles(id,institution_id) ON DELETE RESTRICT,
  CONSTRAINT attendance_correction_id_scope_key UNIQUE (id,institution_id,branch_id),
  CONSTRAINT attendance_correction_review_separation CHECK (
    reviewed_by IS NULL OR reviewed_by<>requested_by
  ),
  CONSTRAINT attendance_correction_review_shape CHECK (
    (status='requested' AND reviewed_by IS NULL AND reviewed_at IS NULL AND decision_reason_code IS NULL)
    OR (status IN ('approved','rejected') AND reviewed_by IS NOT NULL AND reviewed_at IS NOT NULL AND decision_reason_code IS NOT NULL)
  ),
  CONSTRAINT attendance_correction_change_check CHECK (
    requested_status<>previous_status OR requested_note IS DISTINCT FROM previous_note
  )
);

CREATE UNIQUE INDEX attendance_correction_one_pending_per_record
  ON public.attendance_correction_requests(attendance_record_id)
  WHERE status='requested';
CREATE INDEX attendance_correction_branch_status_idx
  ON public.attendance_correction_requests(institution_id,branch_id,status,requested_at DESC);

ALTER TABLE public.attendance_records
  ADD COLUMN last_corrected_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  ADD COLUMN last_corrected_at timestamptz,
  ADD COLUMN last_correction_request_id uuid REFERENCES public.attendance_correction_requests(id) ON DELETE RESTRICT,
  ADD CONSTRAINT attendance_record_correction_shape CHECK (
    (last_corrected_by IS NULL AND last_corrected_at IS NULL AND last_correction_request_id IS NULL)
    OR (last_corrected_by IS NOT NULL AND last_corrected_at IS NOT NULL AND last_correction_request_id IS NOT NULL)
  );

ALTER TABLE public.attendance_correction_requests ENABLE ROW LEVEL SECURITY;
CREATE POLICY attendance_corrections_scoped_read ON public.attendance_correction_requests
  FOR SELECT TO authenticated
  USING (
    app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[])
    OR (app_private.actor_has_role(institution_id,branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(batch_id))
  );

GRANT SELECT ON public.attendance_correction_requests,public.attendance_records TO authenticated;
REVOKE INSERT,UPDATE,DELETE ON public.attendance_records FROM PUBLIC,anon,authenticated;
REVOKE INSERT,UPDATE,DELETE ON public.attendance_correction_requests FROM PUBLIC,anon,authenticated;

CREATE FUNCTION public.bulk_mark_attendance(p_session_id uuid,p_records jsonb)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_session public.attendance_sessions%ROWTYPE;
  v_item jsonb;
  v_student_id uuid;
  v_status text;
  v_note text;
  v_count integer;
  v_expected integer;
BEGIN
  SELECT * INTO v_session FROM public.attendance_sessions WHERE id=p_session_id FOR UPDATE;
  IF NOT FOUND OR NOT (
    app_private.actor_has_role(v_session.institution_id,v_session.branch_id,ARRAY['admin','admissions']::public.app_role[])
    OR (app_private.actor_has_role(v_session.institution_id,v_session.branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(v_session.batch_id))
  ) THEN
    RAISE EXCEPTION 'attendance_batch_scope_denied' USING ERRCODE='42501';
  END IF;
  IF v_session.status<>'open' THEN RAISE EXCEPTION 'attendance_session_not_open' USING ERRCODE='55000'; END IF;
  IF p_records IS NULL OR jsonb_typeof(p_records) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'attendance_roster_invalid' USING ERRCODE='22023';
  END IF;
  v_count:=jsonb_array_length(p_records);
  IF v_count<1 OR v_count>250 THEN RAISE EXCEPTION 'attendance_roster_size_out_of_range' USING ERRCODE='22023'; END IF;
  IF (SELECT count(DISTINCT value->>'student_profile_id') FROM jsonb_array_elements(p_records))<>v_count THEN
    RAISE EXCEPTION 'attendance_roster_duplicate_student' USING ERRCODE='22023';
  END IF;
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_records)
  LOOP
    v_student_id:=NULLIF(v_item->>'student_profile_id','')::uuid;
    v_status:=v_item->>'status';
    v_note:=NULLIF(btrim(v_item->>'note'),'');
    IF v_student_id IS NULL OR v_status NOT IN ('present','absent','late','excused')
       OR (v_note IS NOT NULL AND length(v_note)>1000) THEN
      RAISE EXCEPTION 'attendance_record_invalid' USING ERRCODE='22023';
    END IF;
    IF NOT EXISTS(
      SELECT 1 FROM public.enrollments e
      WHERE e.institution_id=v_session.institution_id AND e.branch_id=v_session.branch_id
        AND e.batch_id=v_session.batch_id AND e.student_profile_id=v_student_id
        AND e.status='active' AND e.starts_at<=statement_timestamp()
        AND (e.ends_at IS NULL OR e.ends_at>statement_timestamp())
    ) THEN
      RAISE EXCEPTION 'attendance_student_must_be_active_in_batch' USING ERRCODE='42501';
    END IF;
    INSERT INTO public.attendance_records(
      institution_id,branch_id,session_id,batch_id,student_profile_id,status,marked_by,note
    ) VALUES(
      v_session.institution_id,v_session.branch_id,v_session.id,v_session.batch_id,v_student_id,v_status,auth.uid(),v_note
    )
    ON CONFLICT(session_id,student_profile_id) DO UPDATE
      SET status=EXCLUDED.status,note=EXCLUDED.note,marked_by=EXCLUDED.marked_by,marked_at=statement_timestamp();
  END LOOP;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_session.institution_id,v_session.branch_id,auth.uid(),'attendance.bulk_marked','attendance_sessions',v_session.id,gen_random_uuid(),'accepted');
  RETURN v_count;
END;
$$;

CREATE FUNCTION public.request_attendance_correction(
  p_attendance_record_id uuid,p_requested_status text,p_requested_note text,p_reason_code text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_record public.attendance_records%ROWTYPE;
  v_session public.attendance_sessions%ROWTYPE;
  v_id uuid;
BEGIN
  SELECT * INTO v_record FROM public.attendance_records WHERE id=p_attendance_record_id FOR SHARE;
  IF NOT FOUND OR NOT (
    app_private.actor_has_role(v_record.institution_id,v_record.branch_id,ARRAY['admin','admissions']::public.app_role[])
    OR (app_private.actor_has_role(v_record.institution_id,v_record.branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(v_record.batch_id))
  ) THEN
    RAISE EXCEPTION 'attendance_correction_scope_denied' USING ERRCODE='42501';
  END IF;
  SELECT * INTO v_session FROM public.attendance_sessions WHERE id=v_record.session_id FOR SHARE;
  IF v_session.status<>'locked' THEN RAISE EXCEPTION 'attendance_correction_requires_locked_session' USING ERRCODE='55000'; END IF;
  IF p_requested_status NOT IN ('present','absent','late','excused')
     OR (p_requested_note IS NOT NULL AND length(p_requested_note)>1000)
     OR p_reason_code IS NULL OR p_reason_code !~ '^[a-z0-9_]{1,64}$' THEN
    RAISE EXCEPTION 'attendance_correction_input_invalid' USING ERRCODE='22023';
  END IF;
  IF p_requested_status=v_record.status AND p_requested_note IS NOT DISTINCT FROM v_record.note THEN
    RAISE EXCEPTION 'attendance_correction_no_change' USING ERRCODE='22023';
  END IF;
  INSERT INTO public.attendance_correction_requests(
    institution_id,branch_id,session_id,batch_id,attendance_record_id,student_profile_id,
    previous_status,requested_status,previous_note,requested_note,reason_code,requested_by
  ) VALUES(
    v_record.institution_id,v_record.branch_id,v_record.session_id,v_record.batch_id,v_record.id,v_record.student_profile_id,
    v_record.status,p_requested_status,v_record.note,p_requested_note,p_reason_code,auth.uid()
  ) RETURNING id INTO v_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code)
  VALUES(v_record.institution_id,v_record.branch_id,auth.uid(),'attendance.correction_requested','attendance_correction_requests',v_id,gen_random_uuid(),'accepted',p_reason_code);
  RETURN v_id;
END;
$$;

CREATE FUNCTION public.review_attendance_correction(
  p_correction_request_id uuid,p_approve boolean,p_decision_reason_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_request public.attendance_correction_requests%ROWTYPE;
  v_session public.attendance_sessions%ROWTYPE;
  v_status text;
BEGIN
  SELECT * INTO v_request FROM public.attendance_correction_requests WHERE id=p_correction_request_id FOR UPDATE;
  IF NOT FOUND OR NOT app_private.actor_has_role(v_request.institution_id,v_request.branch_id,ARRAY['admin','admissions']::public.app_role[]) THEN
    RAISE EXCEPTION 'attendance_correction_reviewer_required' USING ERRCODE='42501';
  END IF;
  IF v_request.requested_by=auth.uid() THEN RAISE EXCEPTION 'correction_requester_cannot_review' USING ERRCODE='42501'; END IF;
  IF v_request.status<>'requested' THEN RAISE EXCEPTION 'attendance_correction_not_pending' USING ERRCODE='55000'; END IF;
  IF p_approve IS NULL OR p_decision_reason_code IS NULL OR p_decision_reason_code !~ '^[a-z0-9_]{1,64}$' THEN
    RAISE EXCEPTION 'attendance_correction_decision_invalid' USING ERRCODE='22023';
  END IF;
  SELECT * INTO v_session FROM public.attendance_sessions WHERE id=v_request.session_id FOR UPDATE;
  IF v_session.status<>'locked' THEN RAISE EXCEPTION 'attendance_correction_requires_locked_session' USING ERRCODE='55000'; END IF;
  v_status:=CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END;
  IF p_approve THEN
    UPDATE public.attendance_records
    SET status=v_request.requested_status,note=v_request.requested_note,
        last_corrected_by=auth.uid(),last_corrected_at=statement_timestamp(),last_correction_request_id=v_request.id
    WHERE id=v_request.attendance_record_id;
  END IF;
  UPDATE public.attendance_correction_requests
  SET status=v_status,reviewed_by=auth.uid(),reviewed_at=statement_timestamp(),decision_reason_code=p_decision_reason_code
  WHERE id=v_request.id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code)
  VALUES(v_request.institution_id,v_request.branch_id,auth.uid(),'attendance.correction.'||v_status,'attendance_correction_requests',v_request.id,gen_random_uuid(),'accepted',p_decision_reason_code);
  RETURN v_status;
END;
$$;

REVOKE ALL ON FUNCTION public.bulk_mark_attendance(uuid,jsonb) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.request_attendance_correction(uuid,text,text,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.review_attendance_correction(uuid,boolean,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.bulk_mark_attendance(uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_attendance_correction(uuid,text,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.review_attendance_correction(uuid,boolean,text) TO authenticated;
