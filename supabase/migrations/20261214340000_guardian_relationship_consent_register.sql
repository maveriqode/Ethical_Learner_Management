-- Phase 1Q: staff-managed guardian relationship verification and consent register.
-- Consent records do not create guardian login, data access, or a legal-compliance determination.
-- Apply only to a disposable local Supabase stack until reviewed and explicitly approved.

CREATE TABLE public.guardian_relationships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL REFERENCES public.institutions(id) ON DELETE RESTRICT,
  branch_id uuid NOT NULL,
  student_profile_id uuid NOT NULL,
  relationship text NOT NULL CHECK (relationship IN ('parent','legal_guardian','court_appointed_guardian','other')),
  guardian_full_name text NOT NULL CHECK (length(btrim(guardian_full_name)) BETWEEN 1 AND 160),
  guardian_email text CHECK (guardian_email IS NULL OR (length(guardian_email) BETWEEN 3 AND 254 AND guardian_email=lower(btrim(guardian_email)))),
  guardian_phone text CHECK (guardian_phone IS NULL OR length(guardian_phone) BETWEEN 7 AND 24),
  verification_status text NOT NULL DEFAULT 'pending' CHECK (verification_status IN ('pending','verified','rejected','revoked')),
  verification_method text NOT NULL CHECK (verification_method IN ('in_person','signed_form','verified_digital','other')),
  verification_reference text CHECK (verification_reference IS NULL OR length(verification_reference) BETWEEN 1 AND 160),
  verified_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  verified_at timestamptz,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT guardian_relationships_branch_tenant_fkey
    FOREIGN KEY (branch_id,institution_id) REFERENCES public.branches(id,institution_id) ON DELETE RESTRICT,
  CONSTRAINT guardian_relationships_student_tenant_fkey
    FOREIGN KEY (student_profile_id,institution_id) REFERENCES public.student_profiles(id,institution_id) ON DELETE RESTRICT,
  CONSTRAINT guardian_relationships_id_scope_key UNIQUE (id,institution_id,branch_id),
  CONSTRAINT guardian_relationships_verification_shape CHECK (
    (verification_status='verified' AND verified_by IS NOT NULL AND verified_at IS NOT NULL)
    OR (verification_status<>'verified' AND verified_by IS NULL AND verified_at IS NULL)
  )
);

CREATE TABLE public.guardian_consent_records (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  student_profile_id uuid NOT NULL,
  guardian_relationship_id uuid NOT NULL,
  purpose_code text NOT NULL CHECK (purpose_code IN ('education_updates','attendance','assessment_results','child_safety','billing')),
  subject_basis text NOT NULL CHECK (subject_basis IN ('child','adult_with_lawful_guardian')),
  notice_version text NOT NULL CHECK (length(btrim(notice_version)) BETWEEN 1 AND 80),
  consent_method text NOT NULL CHECK (consent_method IN ('signed_form','in_person','verified_digital')),
  evidence_reference text CHECK (evidence_reference IS NULL OR length(evidence_reference) BETWEEN 1 AND 160),
  status text NOT NULL DEFAULT 'granted' CHECK (status IN ('granted','withdrawn','expired')),
  received_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz,
  withdrawn_at timestamptz,
  recorded_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT guardian_consent_relationship_fkey
    FOREIGN KEY (guardian_relationship_id,institution_id,branch_id)
    REFERENCES public.guardian_relationships(id,institution_id,branch_id) ON DELETE RESTRICT,
  CONSTRAINT guardian_consent_student_fkey
    FOREIGN KEY (student_profile_id,institution_id)
    REFERENCES public.student_profiles(id,institution_id) ON DELETE RESTRICT,
  CONSTRAINT guardian_consent_id_scope_key UNIQUE (id,institution_id,branch_id),
  CONSTRAINT guardian_consent_expiry_check CHECK (expires_at IS NULL OR expires_at>received_at),
  CONSTRAINT guardian_consent_withdrawal_shape CHECK (
    (status='withdrawn' AND withdrawn_at IS NOT NULL)
    OR (status<>'withdrawn' AND withdrawn_at IS NULL)
  )
);

CREATE UNIQUE INDEX guardian_relationships_one_active_identity
  ON public.guardian_relationships(institution_id,branch_id,student_profile_id,lower(COALESCE(guardian_email,'')),guardian_full_name)
  WHERE verification_status IN ('pending','verified');
CREATE UNIQUE INDEX guardian_consent_one_active_purpose
  ON public.guardian_consent_records(student_profile_id,guardian_relationship_id,purpose_code)
  WHERE status='granted';
CREATE INDEX guardian_relationships_student_idx
  ON public.guardian_relationships(institution_id,branch_id,student_profile_id,created_at DESC);
CREATE INDEX guardian_consent_student_idx
  ON public.guardian_consent_records(institution_id,branch_id,student_profile_id,purpose_code,status);

ALTER TABLE public.guardian_relationships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.guardian_consent_records ENABLE ROW LEVEL SECURITY;

CREATE POLICY guardian_relationships_staff_read ON public.guardian_relationships
  FOR SELECT TO authenticated
  USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));
CREATE POLICY guardian_consent_staff_read ON public.guardian_consent_records
  FOR SELECT TO authenticated
  USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));

GRANT SELECT ON public.guardian_relationships,public.guardian_consent_records TO authenticated;
REVOKE INSERT,UPDATE,DELETE ON public.guardian_relationships,public.guardian_consent_records FROM authenticated,anon,PUBLIC;

CREATE FUNCTION public.create_guardian_relationship(
  p_student_profile_id uuid,
  p_relationship text,
  p_guardian_full_name text,
  p_guardian_email text,
  p_guardian_phone text,
  p_verification_method text,
  p_verification_reference text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_student public.student_profiles%ROWTYPE;
  v_id uuid;
BEGIN
  SELECT * INTO v_student FROM public.student_profiles WHERE id=p_student_profile_id;
  IF NOT FOUND OR v_student.branch_id IS NULL
     OR NOT app_private.actor_can_manage_student(p_student_profile_id) THEN
    RAISE EXCEPTION 'guardian_relationship_scope_denied' USING ERRCODE='42501';
  END IF;
  IF p_relationship NOT IN ('parent','legal_guardian','court_appointed_guardian','other')
     OR p_verification_method NOT IN ('in_person','signed_form','verified_digital','other') THEN
    RAISE EXCEPTION 'guardian_relationship_input_invalid' USING ERRCODE='22023';
  END IF;
  INSERT INTO public.guardian_relationships(
    institution_id,branch_id,student_profile_id,relationship,guardian_full_name,
    guardian_email,guardian_phone,verification_method,verification_reference,created_by
  ) VALUES (
    v_student.institution_id,v_student.branch_id,p_student_profile_id,p_relationship,
    btrim(p_guardian_full_name),NULLIF(lower(btrim(p_guardian_email)), ''),
    NULLIF(btrim(p_guardian_phone),''),p_verification_method,NULLIF(btrim(p_verification_reference),''),auth.uid()
  ) RETURNING id INTO v_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_student.institution_id,v_student.branch_id,auth.uid(),'guardian.relationship_created','guardian_relationships',v_id,gen_random_uuid(),'accepted');
  RETURN v_id;
END;
$$;

CREATE FUNCTION public.verify_guardian_relationship(
  p_relationship_id uuid,
  p_verification_reference text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE v_row public.guardian_relationships%ROWTYPE;
BEGIN
  SELECT * INTO v_row FROM public.guardian_relationships WHERE id=p_relationship_id FOR UPDATE;
  IF NOT FOUND OR NOT app_private.actor_has_role(v_row.institution_id,v_row.branch_id,ARRAY['admin','admissions']::public.app_role[]) THEN
    RAISE EXCEPTION 'guardian_relationship_scope_denied' USING ERRCODE='42501';
  END IF;
  IF v_row.verification_status<>'pending' THEN
    RAISE EXCEPTION 'guardian_relationship_not_pending' USING ERRCODE='55000';
  END IF;
  IF v_row.created_by=auth.uid() THEN
    RAISE EXCEPTION 'guardian_verification_independent_reviewer_required' USING ERRCODE='42501';
  END IF;
  IF length(btrim(COALESCE(p_verification_reference,v_row.verification_reference,'')))=0 THEN
    RAISE EXCEPTION 'guardian_verification_reference_required' USING ERRCODE='22023';
  END IF;
  UPDATE public.guardian_relationships
  SET verification_status='verified',verified_by=auth.uid(),verified_at=statement_timestamp(),
      verification_reference=COALESCE(NULLIF(btrim(p_verification_reference),''),verification_reference),
      updated_at=statement_timestamp()
  WHERE id=p_relationship_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_row.institution_id,v_row.branch_id,auth.uid(),'guardian.relationship_verified','guardian_relationships',p_relationship_id,gen_random_uuid(),'accepted');
END;
$$;

CREATE FUNCTION public.record_guardian_consent(
  p_relationship_id uuid,
  p_purpose_code text,
  p_subject_basis text,
  p_notice_version text,
  p_consent_method text,
  p_evidence_reference text DEFAULT NULL,
  p_expires_at timestamptz DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE v_row public.guardian_relationships%ROWTYPE; v_id uuid;
BEGIN
  SELECT * INTO v_row FROM public.guardian_relationships WHERE id=p_relationship_id FOR SHARE;
  IF NOT FOUND OR NOT app_private.actor_has_role(v_row.institution_id,v_row.branch_id,ARRAY['admin','admissions']::public.app_role[]) THEN
    RAISE EXCEPTION 'guardian_consent_scope_denied' USING ERRCODE='42501';
  END IF;
  IF v_row.verification_status<>'verified' OR v_row.verified_at IS NULL THEN
    RAISE EXCEPTION 'guardian_relationship_verification_required' USING ERRCODE='55000';
  END IF;
  IF v_row.relationship='other'
     OR (p_subject_basis='adult_with_lawful_guardian' AND v_row.relationship NOT IN ('legal_guardian','court_appointed_guardian')) THEN
    RAISE EXCEPTION 'lawful_guardian_relationship_required' USING ERRCODE='42501';
  END IF;
  IF p_purpose_code NOT IN ('education_updates','attendance','assessment_results','child_safety','billing')
     OR p_subject_basis NOT IN ('child','adult_with_lawful_guardian')
     OR p_consent_method NOT IN ('signed_form','in_person','verified_digital')
     OR length(btrim(COALESCE(p_notice_version,''))) NOT BETWEEN 1 AND 80
     OR length(btrim(COALESCE(p_evidence_reference,'')))=0
     OR (p_expires_at IS NOT NULL AND p_expires_at<=statement_timestamp()) THEN
    RAISE EXCEPTION 'guardian_consent_input_invalid' USING ERRCODE='22023';
  END IF;
  WITH expired AS (
    UPDATE public.guardian_consent_records SET status='expired'
    WHERE guardian_relationship_id=p_relationship_id AND purpose_code=p_purpose_code
      AND status='granted' AND expires_at IS NOT NULL AND expires_at<=statement_timestamp()
    RETURNING id
  )
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  SELECT v_row.institution_id,v_row.branch_id,auth.uid(),'guardian.consent_expired','guardian_consent_records',expired.id,gen_random_uuid(),'accepted'
  FROM expired;
  INSERT INTO public.guardian_consent_records(
    institution_id,branch_id,student_profile_id,guardian_relationship_id,purpose_code,
    subject_basis,notice_version,consent_method,evidence_reference,expires_at,recorded_by
  ) VALUES (
    v_row.institution_id,v_row.branch_id,v_row.student_profile_id,p_relationship_id,p_purpose_code,
    p_subject_basis,btrim(p_notice_version),p_consent_method,NULLIF(btrim(p_evidence_reference),''),p_expires_at,auth.uid()
  ) RETURNING id INTO v_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_row.institution_id,v_row.branch_id,auth.uid(),'guardian.consent_recorded','guardian_consent_records',v_id,gen_random_uuid(),'accepted');
  RETURN v_id;
END;
$$;

CREATE FUNCTION public.withdraw_guardian_consent(p_consent_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE v_row public.guardian_consent_records%ROWTYPE;
BEGIN
  SELECT * INTO v_row FROM public.guardian_consent_records WHERE id=p_consent_id FOR UPDATE;
  IF NOT FOUND OR NOT app_private.actor_has_role(v_row.institution_id,v_row.branch_id,ARRAY['admin','admissions']::public.app_role[]) THEN
    RAISE EXCEPTION 'guardian_consent_scope_denied' USING ERRCODE='42501';
  END IF;
  IF v_row.status<>'granted' THEN
    RAISE EXCEPTION 'guardian_consent_not_active' USING ERRCODE='55000';
  END IF;
  UPDATE public.guardian_consent_records SET status='withdrawn',withdrawn_at=statement_timestamp()
  WHERE id=p_consent_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_row.institution_id,v_row.branch_id,auth.uid(),'guardian.consent_withdrawn','guardian_consent_records',p_consent_id,gen_random_uuid(),'accepted');
END;
$$;


CREATE FUNCTION public.revoke_guardian_relationship(p_relationship_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE v_row public.guardian_relationships%ROWTYPE;
BEGIN
  SELECT * INTO v_row FROM public.guardian_relationships WHERE id=p_relationship_id FOR UPDATE;
  IF NOT FOUND OR NOT app_private.actor_has_role(v_row.institution_id,v_row.branch_id,ARRAY['admin','admissions']::public.app_role[]) THEN
    RAISE EXCEPTION 'guardian_relationship_scope_denied' USING ERRCODE='42501';
  END IF;
  IF v_row.verification_status='revoked' THEN
    RAISE EXCEPTION 'guardian_relationship_already_revoked' USING ERRCODE='55000';
  END IF;
  WITH withdrawn AS (
    UPDATE public.guardian_consent_records
    SET status='withdrawn',withdrawn_at=statement_timestamp()
    WHERE guardian_relationship_id=p_relationship_id AND status='granted'
    RETURNING id
  )
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  SELECT v_row.institution_id,v_row.branch_id,auth.uid(),'guardian.consent_withdrawn_by_relationship_revocation',
    'guardian_consent_records',withdrawn.id,gen_random_uuid(),'accepted' FROM withdrawn;
  UPDATE public.guardian_relationships
  SET verification_status='revoked',verified_by=NULL,verified_at=NULL,updated_at=statement_timestamp()
  WHERE id=p_relationship_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_row.institution_id,v_row.branch_id,auth.uid(),'guardian.relationship_revoked','guardian_relationships',p_relationship_id,gen_random_uuid(),'accepted');
END;
$$;

REVOKE ALL ON FUNCTION public.create_guardian_relationship(uuid,text,text,text,text,text,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.verify_guardian_relationship(uuid,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.record_guardian_consent(uuid,text,text,text,text,text,timestamptz) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.withdraw_guardian_consent(uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.revoke_guardian_relationship(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.revoke_guardian_relationship(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_guardian_relationship(uuid,text,text,text,text,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.verify_guardian_relationship(uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_guardian_consent(uuid,text,text,text,text,text,timestamptz) TO authenticated;
GRANT EXECUTE ON FUNCTION public.withdraw_guardian_consent(uuid) TO authenticated;
