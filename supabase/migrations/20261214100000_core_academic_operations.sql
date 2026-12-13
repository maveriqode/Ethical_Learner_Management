-- Phase 1D: core academic operations.
-- This migration is intended for the disposable local Supabase stack first.
-- Do not apply to the hosted project until the full security suite and release gates pass.

CREATE TABLE public.admission_enquiries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL REFERENCES public.institutions(id) ON DELETE RESTRICT,
  branch_id uuid NOT NULL,
  full_name text NOT NULL CHECK (length(btrim(full_name)) BETWEEN 1 AND 160),
  email text CHECK (email IS NULL OR (length(email) BETWEEN 3 AND 254 AND email = lower(btrim(email)))),
  phone text CHECK (phone IS NULL OR length(phone) BETWEEN 7 AND 24),
  course_interest text CHECK (course_interest IS NULL OR length(course_interest) <= 160),
  source text NOT NULL DEFAULT 'manual' CHECK (source IN ('manual','website','referral','campaign','walk_in','other')),
  status text NOT NULL DEFAULT 'new' CHECK (status IN ('new','contacted','qualified','converted','closed')),
  notes text CHECK (notes IS NULL OR length(notes) <= 4000),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT admission_enquiries_branch_tenant_fkey FOREIGN KEY (branch_id,institution_id)
    REFERENCES public.branches(id,institution_id) ON DELETE RESTRICT,
  CONSTRAINT admission_enquiries_id_tenant_branch_key UNIQUE (id,institution_id,branch_id)
);

CREATE TABLE public.admission_applications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL REFERENCES public.institutions(id) ON DELETE RESTRICT,
  branch_id uuid NOT NULL,
  enquiry_id uuid,
  applicant_name text NOT NULL CHECK (length(btrim(applicant_name)) BETWEEN 1 AND 160),
  applicant_email text CHECK (applicant_email IS NULL OR (length(applicant_email) BETWEEN 3 AND 254 AND applicant_email = lower(btrim(applicant_email)))),
  applicant_phone text CHECK (applicant_phone IS NULL OR length(applicant_phone) BETWEEN 7 AND 24),
  course_id uuid,
  status text NOT NULL DEFAULT 'submitted' CHECK (status IN ('draft','submitted','under_review','approved','rejected','withdrawn','converted')),
  submitted_at timestamptz,
  reviewed_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  reviewed_at timestamptz,
  decision_reason text CHECK (decision_reason IS NULL OR length(decision_reason) <= 2000),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT admission_applications_branch_tenant_fkey FOREIGN KEY (branch_id,institution_id)
    REFERENCES public.branches(id,institution_id) ON DELETE RESTRICT,
  CONSTRAINT admission_applications_enquiry_fkey FOREIGN KEY (enquiry_id,institution_id,branch_id)
    REFERENCES public.admission_enquiries(id,institution_id,branch_id) ON DELETE RESTRICT,
  CONSTRAINT admission_applications_review_shape CHECK (
    (status NOT IN ('approved','rejected','converted') OR (reviewed_by IS NOT NULL AND reviewed_at IS NOT NULL))
  ),
  CONSTRAINT admission_applications_id_tenant_branch_key UNIQUE (id,institution_id,branch_id)
);

CREATE TABLE public.courses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL REFERENCES public.institutions(id) ON DELETE RESTRICT,
  branch_id uuid NOT NULL,
  code text NOT NULL CHECK (length(btrim(code)) BETWEEN 1 AND 40),
  name text NOT NULL CHECK (length(btrim(name)) BETWEEN 1 AND 160),
  description text CHECK (description IS NULL OR length(description) <= 4000),
  duration_days integer CHECK (duration_days IS NULL OR duration_days BETWEEN 1 AND 3650),
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','active','archived')),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT courses_branch_tenant_fkey FOREIGN KEY (branch_id,institution_id)
    REFERENCES public.branches(id,institution_id) ON DELETE RESTRICT,
  CONSTRAINT courses_branch_code_key UNIQUE (institution_id,branch_id,code),
  CONSTRAINT courses_id_tenant_branch_key UNIQUE (id,institution_id,branch_id)
);

ALTER TABLE public.admission_applications
  ADD CONSTRAINT admission_applications_course_fkey
  FOREIGN KEY (course_id,institution_id,branch_id)
  REFERENCES public.courses(id,institution_id,branch_id) ON DELETE RESTRICT;

CREATE TABLE public.mentor_profiles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL REFERENCES public.institutions(id) ON DELETE RESTRICT,
  branch_id uuid NOT NULL,
  mentor_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  display_name text NOT NULL CHECK (length(btrim(display_name)) BETWEEN 1 AND 120),
  expertise text[] NOT NULL DEFAULT '{}',
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','inactive')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT mentor_profiles_branch_tenant_fkey FOREIGN KEY (branch_id,institution_id)
    REFERENCES public.branches(id,institution_id) ON DELETE RESTRICT,
  CONSTRAINT mentor_profiles_user_scope_key UNIQUE (institution_id,branch_id,mentor_user_id),
  CONSTRAINT mentor_profiles_id_tenant_branch_key UNIQUE (id,institution_id,branch_id)
);

CREATE TABLE public.batch_schedules (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  batch_id uuid NOT NULL,
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL,
  location text CHECK (location IS NULL OR length(location) <= 240),
  meeting_url text CHECK (meeting_url IS NULL OR length(meeting_url) <= 2048),
  status text NOT NULL DEFAULT 'scheduled' CHECK (status IN ('scheduled','completed','cancelled')),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT batch_schedules_time_check CHECK (ends_at > starts_at),
  CONSTRAINT batch_schedules_batch_fkey FOREIGN KEY (batch_id,institution_id,branch_id)
    REFERENCES public.batches(id,institution_id,branch_id) ON DELETE RESTRICT,
  CONSTRAINT batch_schedules_id_tenant_branch_key UNIQUE (id,institution_id,branch_id)
);

CREATE TABLE public.attendance_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  batch_id uuid NOT NULL,
  schedule_id uuid,
  session_date date NOT NULL,
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL,
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','locked','cancelled')),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT attendance_sessions_time_check CHECK (ends_at > starts_at),
  CONSTRAINT attendance_sessions_batch_fkey FOREIGN KEY (batch_id,institution_id,branch_id)
    REFERENCES public.batches(id,institution_id,branch_id) ON DELETE RESTRICT,
  CONSTRAINT attendance_sessions_schedule_fkey FOREIGN KEY (schedule_id,institution_id,branch_id)
    REFERENCES public.batch_schedules(id,institution_id,branch_id) ON DELETE RESTRICT,
  CONSTRAINT attendance_sessions_id_tenant_branch_key UNIQUE (id,institution_id,branch_id)
);

CREATE TABLE public.attendance_records (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  session_id uuid NOT NULL,
  batch_id uuid NOT NULL,
  student_profile_id uuid NOT NULL,
  status text NOT NULL CHECK (status IN ('present','absent','late','excused')),
  marked_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  marked_at timestamptz NOT NULL DEFAULT now(),
  note text CHECK (note IS NULL OR length(note) <= 1000),
  CONSTRAINT attendance_records_session_fkey FOREIGN KEY (session_id,institution_id,branch_id)
    REFERENCES public.attendance_sessions(id,institution_id,branch_id) ON DELETE RESTRICT,
  CONSTRAINT attendance_records_batch_fkey FOREIGN KEY (batch_id,institution_id,branch_id)
    REFERENCES public.batches(id,institution_id,branch_id) ON DELETE RESTRICT,
  CONSTRAINT attendance_records_student_fkey FOREIGN KEY (student_profile_id,institution_id)
    REFERENCES public.student_profiles(id,institution_id) ON DELETE RESTRICT,
  CONSTRAINT attendance_records_one_per_session UNIQUE (session_id,student_profile_id)
);

CREATE TABLE public.learner_contacts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  student_profile_id uuid NOT NULL,
  relationship text NOT NULL CHECK (relationship IN ('parent','guardian','emergency','other')),
  full_name text NOT NULL CHECK (length(btrim(full_name)) BETWEEN 1 AND 160),
  phone text CHECK (phone IS NULL OR length(phone) BETWEEN 7 AND 24),
  email text CHECK (email IS NULL OR (length(email) BETWEEN 3 AND 254 AND email = lower(btrim(email)))),
  is_primary boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT learner_contacts_student_fkey FOREIGN KEY (student_profile_id,institution_id)
    REFERENCES public.student_profiles(id,institution_id) ON DELETE RESTRICT
);

CREATE TABLE public.private_document_metadata (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid,
  student_profile_id uuid NOT NULL,
  storage_bucket text NOT NULL DEFAULT 'learner-private' CHECK (storage_bucket = 'learner-private'),
  storage_path text NOT NULL CHECK (length(storage_path) BETWEEN 1 AND 512 AND storage_path !~ '(^/|\.\.|//)'),
  original_filename text NOT NULL CHECK (length(original_filename) BETWEEN 1 AND 255),
  content_type text NOT NULL CHECK (length(content_type) BETWEEN 3 AND 120),
  size_bytes bigint NOT NULL CHECK (size_bytes BETWEEN 1 AND 26214400),
  uploaded_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT private_document_metadata_student_fkey FOREIGN KEY (student_profile_id,institution_id)
    REFERENCES public.student_profiles(id,institution_id) ON DELETE RESTRICT,
  CONSTRAINT private_document_metadata_branch_fkey FOREIGN KEY (branch_id,institution_id)
    REFERENCES public.branches(id,institution_id) ON DELETE RESTRICT,
  CONSTRAINT private_document_metadata_path_unique UNIQUE (storage_bucket,storage_path)
);

CREATE INDEX admission_enquiries_pipeline_idx ON public.admission_enquiries(institution_id,branch_id,status,created_at DESC);
CREATE INDEX admission_applications_review_idx ON public.admission_applications(institution_id,branch_id,status,created_at DESC);
CREATE INDEX courses_status_idx ON public.courses(institution_id,branch_id,status,name);
CREATE INDEX mentor_profiles_user_idx ON public.mentor_profiles(mentor_user_id,institution_id,branch_id,status);
CREATE INDEX batch_schedules_batch_time_idx ON public.batch_schedules(institution_id,branch_id,batch_id,starts_at);
CREATE INDEX attendance_sessions_batch_date_idx ON public.attendance_sessions(institution_id,branch_id,batch_id,session_date DESC);
CREATE INDEX attendance_records_student_idx ON public.attendance_records(institution_id,student_profile_id,marked_at DESC);
CREATE INDEX learner_contacts_student_idx ON public.learner_contacts(institution_id,student_profile_id);
CREATE INDEX private_document_student_idx ON public.private_document_metadata(institution_id,student_profile_id,created_at DESC);

-- Sensitive admission lifecycle changes are written to the append-only audit stream.
CREATE FUNCTION app_private.audit_academic_change()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_action text;
  v_id uuid;
  v_institution_id uuid;
  v_branch_id uuid;
BEGIN
  v_id := (to_jsonb(NEW)->>'id')::uuid;
  v_institution_id := (to_jsonb(NEW)->>'institution_id')::uuid;
  v_branch_id := (to_jsonb(NEW)->>'branch_id')::uuid;
  IF TG_OP = 'INSERT' THEN
    v_action := replace(TG_TABLE_NAME, '_', '.') || '.created';
  ELSIF TG_OP = 'UPDATE' AND to_jsonb(OLD)->>'status' IS DISTINCT FROM to_jsonb(NEW)->>'status' THEN
    v_action := replace(TG_TABLE_NAME, '_', '.') || '.status_changed';
  ELSE
    RETURN NEW;
  END IF;
  INSERT INTO public.audit_events(institution_id, branch_id, actor_user_id, action, entity_type, entity_id, request_id, outcome)
  VALUES (v_institution_id, v_branch_id, auth.uid(), 'academic.' || v_action, TG_TABLE_NAME, v_id, gen_random_uuid(), 'accepted');
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION app_private.audit_academic_change() FROM PUBLIC, anon, authenticated;

CREATE TRIGGER admission_enquiries_audit
AFTER INSERT OR UPDATE ON public.admission_enquiries
FOR EACH ROW EXECUTE FUNCTION app_private.audit_academic_change();
CREATE TRIGGER admission_applications_audit
AFTER INSERT OR UPDATE ON public.admission_applications
FOR EACH ROW EXECUTE FUNCTION app_private.audit_academic_change();

-- All new tables are RLS protected before any authenticated Data API grants.
ALTER TABLE public.admission_enquiries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.admission_applications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.courses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.mentor_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.batch_schedules ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.learner_contacts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.private_document_metadata ENABLE ROW LEVEL SECURITY;

CREATE POLICY admission_enquiries_staff_read ON public.admission_enquiries FOR SELECT TO authenticated
  USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));
CREATE POLICY admission_enquiries_staff_insert ON public.admission_enquiries FOR INSERT TO authenticated
  WITH CHECK (created_by = (SELECT auth.uid()) AND app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));
CREATE POLICY admission_enquiries_staff_update ON public.admission_enquiries FOR UPDATE TO authenticated
  USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]))
  WITH CHECK (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));

CREATE POLICY admission_applications_staff_read ON public.admission_applications FOR SELECT TO authenticated
  USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));
CREATE POLICY admission_applications_staff_insert ON public.admission_applications FOR INSERT TO authenticated
  WITH CHECK (created_by = (SELECT auth.uid()) AND app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));
CREATE POLICY admission_applications_staff_update ON public.admission_applications FOR UPDATE TO authenticated
  USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]))
  WITH CHECK (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));

CREATE POLICY courses_staff_read ON public.courses FOR SELECT TO authenticated
  USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions','mentor']::public.app_role[]));
CREATE POLICY courses_admin_write ON public.courses FOR ALL TO authenticated
  USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin']::public.app_role[]))
  WITH CHECK (created_by = (SELECT auth.uid()) AND app_private.actor_has_role(institution_id,branch_id,ARRAY['admin']::public.app_role[]));

CREATE POLICY mentor_profiles_staff_read ON public.mentor_profiles FOR SELECT TO authenticated
  USING (mentor_user_id = (SELECT auth.uid()) OR app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));
CREATE POLICY mentor_profiles_admin_write ON public.mentor_profiles FOR ALL TO authenticated
  USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin']::public.app_role[]))
  WITH CHECK (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin']::public.app_role[]));

CREATE POLICY batch_schedules_scoped_read ON public.batch_schedules FOR SELECT TO authenticated
  USING (app_private.actor_can_access_batch(batch_id));
CREATE POLICY batch_schedules_staff_write ON public.batch_schedules FOR ALL TO authenticated
  USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]))
  WITH CHECK (created_by = (SELECT auth.uid()) AND app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));

CREATE POLICY attendance_sessions_scoped_read ON public.attendance_sessions FOR SELECT TO authenticated
  USING (app_private.actor_can_access_batch(batch_id));
CREATE POLICY attendance_sessions_staff_write ON public.attendance_sessions FOR ALL TO authenticated
  USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]))
  WITH CHECK (created_by = (SELECT auth.uid()) AND app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));

CREATE POLICY attendance_records_scoped_read ON public.attendance_records FOR SELECT TO authenticated
  USING (app_private.actor_can_access_student(student_profile_id) AND app_private.actor_can_access_batch(batch_id));
CREATE POLICY attendance_records_staff_write ON public.attendance_records FOR ALL TO authenticated
  USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions','mentor']::public.app_role[]))
  WITH CHECK (marked_by = (SELECT auth.uid()) AND (
    app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[])
    OR (app_private.actor_has_role(institution_id,branch_id,ARRAY['mentor']::public.app_role[]) AND app_private.actor_can_access_batch(batch_id))
  ));

CREATE FUNCTION app_private.actor_can_manage_student(p_student_profile_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.student_profiles AS sp
    WHERE sp.id = p_student_profile_id
      AND app_private.actor_has_role(sp.institution_id, sp.branch_id, ARRAY['admin','admissions']::public.app_role[])
  );
$$;

REVOKE ALL ON FUNCTION app_private.actor_can_manage_student(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION app_private.actor_can_manage_student(uuid) TO authenticated;

CREATE POLICY learner_contacts_scoped_read ON public.learner_contacts FOR SELECT TO authenticated
  USING (app_private.actor_can_access_student(student_profile_id));
CREATE POLICY learner_contacts_staff_write ON public.learner_contacts FOR ALL TO authenticated
  USING (app_private.actor_has_role(institution_id,(SELECT branch_id FROM public.student_profiles WHERE id=student_profile_id),ARRAY['admin','admissions']::public.app_role[]))
  WITH CHECK (app_private.actor_has_role(institution_id,(SELECT branch_id FROM public.student_profiles WHERE id=student_profile_id),ARRAY['admin','admissions']::public.app_role[]));

CREATE POLICY private_document_metadata_scoped_read ON public.private_document_metadata FOR SELECT TO authenticated
  USING (app_private.actor_can_access_student(student_profile_id));
CREATE POLICY private_document_metadata_staff_insert ON public.private_document_metadata FOR INSERT TO authenticated
  WITH CHECK (uploaded_by = (SELECT auth.uid()) AND app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));

GRANT SELECT, INSERT, UPDATE ON public.admission_enquiries, public.admission_applications TO authenticated;
GRANT SELECT ON public.courses, public.mentor_profiles, public.batch_schedules, public.attendance_sessions, public.attendance_records, public.learner_contacts, public.private_document_metadata TO authenticated;
GRANT INSERT, UPDATE ON public.courses, public.mentor_profiles, public.batch_schedules, public.attendance_sessions, public.attendance_records, public.learner_contacts, public.private_document_metadata TO authenticated;
