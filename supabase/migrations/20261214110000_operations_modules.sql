-- Phase 1E: finance, learning delivery, credentials and communication foundations.
-- Local/disposable Supabase only until the complete validation and security review passes.

CREATE TABLE public.fee_invoices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL REFERENCES public.institutions(id) ON DELETE RESTRICT,
  branch_id uuid NOT NULL,
  student_profile_id uuid NOT NULL,
  invoice_number text NOT NULL CHECK (length(btrim(invoice_number)) BETWEEN 1 AND 64),
  currency char(3) NOT NULL DEFAULT 'INR' CHECK (currency = upper(currency)),
  subtotal_minor bigint NOT NULL CHECK (subtotal_minor >= 0),
  tax_minor bigint NOT NULL DEFAULT 0 CHECK (tax_minor >= 0),
  total_minor bigint GENERATED ALWAYS AS (subtotal_minor + tax_minor) STORED,
  due_date date,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','issued','partially_paid','paid','overdue','void')),
  description text CHECK (description IS NULL OR length(description) <= 2000),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (institution_id,branch_id,invoice_number),
  UNIQUE (id,institution_id,branch_id),
  FOREIGN KEY (branch_id,institution_id) REFERENCES public.branches(id,institution_id) ON DELETE RESTRICT,
  FOREIGN KEY (student_profile_id,institution_id) REFERENCES public.student_profiles(id,institution_id) ON DELETE RESTRICT
);

CREATE TABLE public.fee_receipts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  invoice_id uuid NOT NULL,
  amount_minor bigint NOT NULL CHECK (amount_minor > 0),
  currency char(3) NOT NULL DEFAULT 'INR' CHECK (currency = upper(currency)),
  received_at timestamptz NOT NULL DEFAULT now(),
  method text NOT NULL CHECK (method IN ('cash','bank_transfer','upi_manual','cheque','other')),
  reference_note text CHECK (reference_note IS NULL OR length(reference_note) <= 240),
  status text NOT NULL DEFAULT 'recorded' CHECK (status IN ('recorded','reversed')),
  recorded_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (invoice_id,institution_id,branch_id) REFERENCES public.fee_invoices(id,institution_id,branch_id) ON DELETE RESTRICT
);

CREATE TABLE public.assessments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  batch_id uuid NOT NULL,
  title text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 180),
  instructions text CHECK (instructions IS NULL OR length(instructions) <= 8000),
  assessment_type text NOT NULL DEFAULT 'assignment' CHECK (assessment_type IN ('assignment','quiz','exam','project')),
  total_marks numeric(9,2) NOT NULL CHECK (total_marks > 0),
  opens_at timestamptz,
  closes_at timestamptz,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','published','closed','archived')),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (closes_at IS NULL OR opens_at IS NULL OR closes_at > opens_at),
  UNIQUE (id,institution_id,branch_id),
  FOREIGN KEY (batch_id,institution_id,branch_id) REFERENCES public.batches(id,institution_id,branch_id) ON DELETE RESTRICT
);

CREATE TABLE public.assessment_submissions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  assessment_id uuid NOT NULL,
  student_profile_id uuid NOT NULL,
  submitted_at timestamptz NOT NULL DEFAULT now(),
  submission_text text CHECK (submission_text IS NULL OR length(submission_text) <= 20000),
  attachment_path text CHECK (attachment_path IS NULL OR (length(attachment_path) BETWEEN 1 AND 512 AND attachment_path !~ '(^/|\.\.|//)')),
  marks_awarded numeric(9,2) CHECK (marks_awarded IS NULL OR marks_awarded >= 0),
  feedback text CHECK (feedback IS NULL OR length(feedback) <= 4000),
  status text NOT NULL DEFAULT 'submitted' CHECK (status IN ('submitted','late','graded','returned')),
  graded_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  graded_at timestamptz,
  UNIQUE (assessment_id,student_profile_id),
  FOREIGN KEY (assessment_id,institution_id,branch_id) REFERENCES public.assessments(id,institution_id,branch_id) ON DELETE RESTRICT,
  FOREIGN KEY (student_profile_id,institution_id) REFERENCES public.student_profiles(id,institution_id) ON DELETE RESTRICT
);

CREATE TABLE public.live_class_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  batch_id uuid NOT NULL,
  title text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 180),
  provider text NOT NULL DEFAULT 'external' CHECK (provider IN ('external','zoom','google_meet','teams','other')),
  join_url text CHECK (join_url IS NULL OR length(join_url) <= 2048),
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL,
  status text NOT NULL DEFAULT 'scheduled' CHECK (status IN ('scheduled','live','completed','cancelled')),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (ends_at > starts_at),
  UNIQUE (id,institution_id,branch_id),
  FOREIGN KEY (batch_id,institution_id,branch_id) REFERENCES public.batches(id,institution_id,branch_id) ON DELETE RESTRICT
);

CREATE TABLE public.learner_certificates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  student_profile_id uuid NOT NULL,
  certificate_number text NOT NULL CHECK (length(btrim(certificate_number)) BETWEEN 4 AND 80),
  title text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 180),
  issued_at timestamptz,
  expires_at timestamptz,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','issued','revoked')),
  verification_token_hash text UNIQUE,
  issued_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (expires_at IS NULL OR issued_at IS NULL OR expires_at > issued_at),
  UNIQUE (institution_id,certificate_number),
  FOREIGN KEY (branch_id,institution_id) REFERENCES public.branches(id,institution_id) ON DELETE RESTRICT,
  FOREIGN KEY (student_profile_id,institution_id) REFERENCES public.student_profiles(id,institution_id) ON DELETE RESTRICT
);

CREATE TABLE public.institution_announcements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL REFERENCES public.institutions(id) ON DELETE RESTRICT,
  branch_id uuid NOT NULL,
  title text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 180),
  body text NOT NULL CHECK (length(btrim(body)) BETWEEN 1 AND 12000),
  audience text NOT NULL DEFAULT 'all' CHECK (audience IN ('all','students','mentors','staff')),
  publish_at timestamptz,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','published','archived')),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (id,institution_id,branch_id),
  FOREIGN KEY (branch_id,institution_id) REFERENCES public.branches(id,institution_id) ON DELETE RESTRICT
);

CREATE TABLE public.user_notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL REFERENCES public.institutions(id) ON DELETE RESTRICT,
  recipient_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 180),
  body text NOT NULL CHECK (length(btrim(body)) BETWEEN 1 AND 4000),
  category text NOT NULL DEFAULT 'general' CHECK (category IN ('general','admissions','finance','attendance','assessment','certificate','system')),
  read_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX fee_invoices_student_idx ON public.fee_invoices(institution_id,student_profile_id,due_date DESC);
CREATE INDEX fee_receipts_invoice_idx ON public.fee_receipts(institution_id,invoice_id,received_at DESC);
CREATE INDEX assessments_batch_idx ON public.assessments(institution_id,branch_id,batch_id,status);
CREATE INDEX assessment_submissions_student_idx ON public.assessment_submissions(institution_id,student_profile_id,submitted_at DESC);
CREATE INDEX live_class_batch_idx ON public.live_class_sessions(institution_id,branch_id,batch_id,starts_at DESC);
CREATE INDEX certificates_student_idx ON public.learner_certificates(institution_id,student_profile_id,created_at DESC);
CREATE INDEX announcements_publish_idx ON public.institution_announcements(institution_id,branch_id,status,publish_at);
CREATE INDEX notifications_inbox_idx ON public.user_notifications(recipient_user_id,created_at DESC);

ALTER TABLE public.fee_invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fee_receipts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.assessments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.assessment_submissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.live_class_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.learner_certificates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.institution_announcements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_notifications ENABLE ROW LEVEL SECURITY;

CREATE POLICY fee_invoices_finance_read ON public.fee_invoices FOR SELECT TO authenticated
USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','finance']::public.app_role[]) OR app_private.actor_can_access_student(student_profile_id));
CREATE POLICY fee_invoices_finance_insert ON public.fee_invoices FOR INSERT TO authenticated
WITH CHECK (created_by=(SELECT auth.uid()) AND app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','finance']::public.app_role[]));
CREATE POLICY fee_invoices_finance_update ON public.fee_invoices FOR UPDATE TO authenticated
USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','finance']::public.app_role[]))
WITH CHECK (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','finance']::public.app_role[]));

CREATE POLICY fee_receipts_finance_read ON public.fee_receipts FOR SELECT TO authenticated
USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','finance']::public.app_role[]));
CREATE POLICY fee_receipts_finance_insert ON public.fee_receipts FOR INSERT TO authenticated
WITH CHECK (recorded_by=(SELECT auth.uid()) AND app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','finance']::public.app_role[]));

CREATE POLICY assessments_batch_read ON public.assessments FOR SELECT TO authenticated
USING (app_private.actor_can_access_batch(batch_id));
CREATE POLICY assessments_staff_insert ON public.assessments FOR INSERT TO authenticated
WITH CHECK (created_by=(SELECT auth.uid()) AND app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','mentor']::public.app_role[]));
CREATE POLICY assessments_staff_update ON public.assessments FOR UPDATE TO authenticated
USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','mentor']::public.app_role[]))
WITH CHECK (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','mentor']::public.app_role[]));

CREATE POLICY assessment_submissions_scoped_read ON public.assessment_submissions FOR SELECT TO authenticated
USING (app_private.actor_can_access_student(student_profile_id) OR app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','mentor']::public.app_role[]));
CREATE POLICY assessment_submissions_student_insert ON public.assessment_submissions FOR INSERT TO authenticated
WITH CHECK (app_private.actor_can_access_student(student_profile_id));
CREATE POLICY assessment_submissions_staff_update ON public.assessment_submissions FOR UPDATE TO authenticated
USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','mentor']::public.app_role[]))
WITH CHECK (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','mentor']::public.app_role[]));

CREATE POLICY live_class_batch_read ON public.live_class_sessions FOR SELECT TO authenticated
USING (app_private.actor_can_access_batch(batch_id));
CREATE POLICY live_class_staff_insert ON public.live_class_sessions FOR INSERT TO authenticated
WITH CHECK (created_by=(SELECT auth.uid()) AND app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','mentor']::public.app_role[]));
CREATE POLICY live_class_staff_update ON public.live_class_sessions FOR UPDATE TO authenticated
USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','mentor']::public.app_role[]))
WITH CHECK (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','mentor']::public.app_role[]));

CREATE POLICY certificates_scoped_read ON public.learner_certificates FOR SELECT TO authenticated
USING (app_private.actor_can_access_student(student_profile_id) OR app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));
CREATE POLICY certificates_staff_insert ON public.learner_certificates FOR INSERT TO authenticated
WITH CHECK (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));
CREATE POLICY certificates_admin_update ON public.learner_certificates FOR UPDATE TO authenticated
USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin']::public.app_role[]))
WITH CHECK (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin']::public.app_role[]));

CREATE POLICY announcements_scoped_read ON public.institution_announcements FOR SELECT TO authenticated
USING ((status='published' AND (publish_at IS NULL OR publish_at<=now())) OR app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions','mentor']::public.app_role[]));
CREATE POLICY announcements_staff_insert ON public.institution_announcements FOR INSERT TO authenticated
WITH CHECK (created_by=(SELECT auth.uid()) AND app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));
CREATE POLICY announcements_staff_update ON public.institution_announcements FOR UPDATE TO authenticated
USING (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]))
WITH CHECK (app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','admissions']::public.app_role[]));

CREATE POLICY notifications_recipient_read ON public.user_notifications FOR SELECT TO authenticated
USING (recipient_user_id=(SELECT auth.uid()));
CREATE POLICY notifications_recipient_update ON public.user_notifications FOR UPDATE TO authenticated
USING (recipient_user_id=(SELECT auth.uid()))
WITH CHECK (recipient_user_id=(SELECT auth.uid()));

GRANT SELECT,INSERT,UPDATE ON public.fee_invoices TO authenticated;
GRANT SELECT,INSERT ON public.fee_receipts TO authenticated;
GRANT SELECT,INSERT,UPDATE ON public.assessments,public.assessment_submissions,public.live_class_sessions TO authenticated;
GRANT SELECT,INSERT,UPDATE ON public.learner_certificates TO authenticated;
GRANT SELECT,INSERT,UPDATE ON public.institution_announcements TO authenticated;
GRANT SELECT,UPDATE ON public.user_notifications TO authenticated;
