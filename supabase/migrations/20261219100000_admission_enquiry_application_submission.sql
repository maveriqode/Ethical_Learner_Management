-- Create a submitted application from an existing, tenant-scoped admission enquiry.
-- Idempotency is enforced both by row locking and a partial unique index.
CREATE UNIQUE INDEX IF NOT EXISTS admission_applications_one_per_enquiry
  ON public.admission_applications(enquiry_id)
  WHERE enquiry_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.create_admission_application_from_enquiry(
  p_enquiry_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, auth, pg_temp
AS $$
DECLARE
  v_enquiry public.admission_enquiries%ROWTYPE;
  v_application public.admission_applications%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='28000', MESSAGE='authenticated actor required';
  END IF;

  SELECT * INTO v_enquiry
  FROM public.admission_enquiries
  WHERE id=p_enquiry_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'admission_enquiry_not_found' USING ERRCODE='23503';
  END IF;

  IF NOT app_private.actor_has_role(
    v_enquiry.institution_id,
    v_enquiry.branch_id,
    ARRAY['admin','admissions']::public.app_role[]
  ) THEN
    RAISE EXCEPTION 'admissions_or_administrator_required' USING ERRCODE='42501';
  END IF;

  IF v_enquiry.status='closed' THEN
    RAISE EXCEPTION 'closed_enquiry_cannot_be_submitted' USING ERRCODE='23514';
  END IF;

  SELECT * INTO v_application
  FROM public.admission_applications
  WHERE enquiry_id=v_enquiry.id
  FOR UPDATE;

  IF FOUND THEN
    RETURN jsonb_build_object(
      'applicationId',v_application.id,
      'status',v_application.status,
      'created',false
    );
  END IF;

  INSERT INTO public.admission_applications(
    institution_id,branch_id,enquiry_id,applicant_name,applicant_email,
    applicant_phone,status,submitted_at,created_by
  ) VALUES (
    v_enquiry.institution_id,v_enquiry.branch_id,v_enquiry.id,
    v_enquiry.full_name,v_enquiry.email,v_enquiry.phone,
    'submitted',statement_timestamp(),auth.uid()
  )
  RETURNING * INTO v_application;

  IF v_enquiry.status<>'converted' THEN
    UPDATE public.admission_enquiries
    SET status='converted',updated_at=statement_timestamp()
    WHERE id=v_enquiry.id;
  END IF;

  RETURN jsonb_build_object(
    'applicationId',v_application.id,
    'status',v_application.status,
    'created',true
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_admission_application_from_enquiry(uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.create_admission_application_from_enquiry(uuid)
  TO authenticated;
