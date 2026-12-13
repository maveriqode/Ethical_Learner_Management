-- Phase 1R: finance instalment schedules, receipt allocation and controlled manual refunds.
-- Payment gateway execution remains disabled; processing records an external/manual evidence reference only.

CREATE TABLE public.fee_invoice_installments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  invoice_id uuid NOT NULL,
  installment_no integer NOT NULL CHECK (installment_no BETWEEN 1 AND 24),
  label text NOT NULL CHECK (length(btrim(label)) BETWEEN 1 AND 120),
  amount_minor bigint NOT NULL CHECK (amount_minor > 0),
  paid_minor bigint NOT NULL DEFAULT 0 CHECK (paid_minor>=0 AND paid_minor<=amount_minor),
  due_date date NOT NULL,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','partially_paid','paid')),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fee_installments_invoice_fkey
    FOREIGN KEY (invoice_id,institution_id,branch_id)
    REFERENCES public.fee_invoices(id,institution_id,branch_id) ON DELETE RESTRICT,
  CONSTRAINT fee_installments_id_scope_key UNIQUE (id,institution_id,branch_id),
  CONSTRAINT fee_installments_number_key UNIQUE (invoice_id,installment_no),
  CONSTRAINT fee_installments_paid_state CHECK (
    (paid_minor=0 AND status='pending') OR
    (paid_minor>0 AND paid_minor<amount_minor AND status='partially_paid') OR
    (paid_minor=amount_minor AND status='paid')
  )
);

CREATE TABLE public.fee_receipt_installment_allocations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  invoice_id uuid NOT NULL,
  receipt_id uuid NOT NULL REFERENCES public.fee_receipts(id) ON DELETE RESTRICT,
  installment_id uuid NOT NULL,
  amount_minor bigint NOT NULL CHECK (amount_minor>0),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fee_allocation_invoice_fkey
    FOREIGN KEY (invoice_id,institution_id,branch_id)
    REFERENCES public.fee_invoices(id,institution_id,branch_id) ON DELETE RESTRICT,
  CONSTRAINT fee_allocation_installment_fkey
    FOREIGN KEY (installment_id,institution_id,branch_id)
    REFERENCES public.fee_invoice_installments(id,institution_id,branch_id) ON DELETE RESTRICT,
  CONSTRAINT fee_allocation_one_receipt_installment UNIQUE (receipt_id,installment_id)
);

CREATE TABLE public.fee_refund_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  institution_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  invoice_id uuid NOT NULL,
  amount_minor bigint NOT NULL CHECK (amount_minor>0),
  currency char(3) NOT NULL CHECK (currency=upper(currency)),
  reason_code text NOT NULL CHECK (reason_code ~ '^[a-z0-9_]{1,64}$'),
  details text CHECK (details IS NULL OR length(details)<=2000),
  status text NOT NULL DEFAULT 'requested' CHECK (status IN ('requested','approved','rejected','processed')),
  requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  approved_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  decision_reason_code text CHECK (decision_reason_code IS NULL OR decision_reason_code ~ '^[a-z0-9_]{1,64}$'),
  processed_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  evidence_reference text CHECK (evidence_reference IS NULL OR length(evidence_reference) BETWEEN 1 AND 160),
  requested_at timestamptz NOT NULL DEFAULT now(),
  decided_at timestamptz,
  processed_at timestamptz,
  CONSTRAINT fee_refund_invoice_fkey
    FOREIGN KEY (invoice_id,institution_id,branch_id)
    REFERENCES public.fee_invoices(id,institution_id,branch_id) ON DELETE RESTRICT,
  CONSTRAINT fee_refund_id_scope_key UNIQUE (id,institution_id,branch_id),
  CONSTRAINT fee_refund_separation_check CHECK (
    (approved_by IS NULL OR approved_by<>requested_by)
    AND (processed_by IS NULL OR processed_by<>requested_by)
    AND (
      (status='requested' AND approved_by IS NULL AND decided_at IS NULL AND processed_by IS NULL AND processed_at IS NULL AND evidence_reference IS NULL)
      OR (status IN ('approved','rejected') AND approved_by IS NOT NULL AND decided_at IS NOT NULL AND processed_by IS NULL AND processed_at IS NULL AND evidence_reference IS NULL)
      OR (status='processed' AND approved_by IS NOT NULL AND decided_at IS NOT NULL AND processed_by IS NOT NULL AND processed_at IS NOT NULL AND evidence_reference IS NOT NULL)
    )
  )
);

CREATE INDEX fee_installments_invoice_due_idx
  ON public.fee_invoice_installments(institution_id,branch_id,invoice_id,installment_no);
CREATE INDEX fee_allocations_invoice_idx
  ON public.fee_receipt_installment_allocations(institution_id,branch_id,invoice_id,created_at);
CREATE INDEX fee_refund_requests_invoice_idx
  ON public.fee_refund_requests(institution_id,branch_id,invoice_id,status,requested_at DESC);

ALTER TABLE public.fee_invoice_installments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fee_receipt_installment_allocations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fee_refund_requests ENABLE ROW LEVEL SECURITY;

CREATE POLICY fee_installments_scoped_read ON public.fee_invoice_installments
  FOR SELECT TO authenticated
  USING (
    app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','finance']::public.app_role[])
    OR EXISTS (
      SELECT 1 FROM public.fee_invoices fi
      WHERE fi.id=invoice_id AND fi.institution_id=fee_invoice_installments.institution_id AND fi.branch_id=fee_invoice_installments.branch_id
        AND app_private.actor_can_access_student(fi.student_profile_id)
    )
  );
CREATE POLICY fee_allocations_scoped_read ON public.fee_receipt_installment_allocations
  FOR SELECT TO authenticated
  USING (
    app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','finance']::public.app_role[])
    OR EXISTS (
      SELECT 1 FROM public.fee_invoices fi
      WHERE fi.id=invoice_id AND fi.institution_id=fee_receipt_installment_allocations.institution_id AND fi.branch_id=fee_receipt_installment_allocations.branch_id
        AND app_private.actor_can_access_student(fi.student_profile_id)
    )
  );
CREATE POLICY fee_refunds_scoped_read ON public.fee_refund_requests
  FOR SELECT TO authenticated
  USING (
    app_private.actor_has_role(institution_id,branch_id,ARRAY['admin','finance']::public.app_role[])
    OR EXISTS (
      SELECT 1 FROM public.fee_invoices fi
      WHERE fi.id=invoice_id AND fi.institution_id=fee_refund_requests.institution_id AND fi.branch_id=fee_refund_requests.branch_id
        AND app_private.actor_can_access_student(fi.student_profile_id)
    )
  );

GRANT SELECT ON public.fee_invoice_installments,public.fee_receipt_installment_allocations,public.fee_refund_requests TO authenticated;
REVOKE INSERT,UPDATE,DELETE ON public.fee_invoice_installments,public.fee_receipt_installment_allocations,public.fee_refund_requests FROM PUBLIC,anon,authenticated;

CREATE FUNCTION public.create_fee_invoice_installments(p_invoice_id uuid,p_installments jsonb)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_invoice public.fee_invoices%ROWTYPE;
  v_item jsonb;
  v_count integer;
  v_no integer;
  v_expected integer:=1;
  v_amount bigint;
  v_sum bigint:=0;
  v_due date;
  v_previous_due date;
  v_label text;
BEGIN
  SELECT * INTO v_invoice FROM public.fee_invoices WHERE id=p_invoice_id FOR UPDATE;
  IF NOT FOUND OR NOT app_private.actor_has_role(v_invoice.institution_id,v_invoice.branch_id,ARRAY['admin','finance']::public.app_role[]) THEN
    RAISE EXCEPTION 'finance_or_administrator_required' USING ERRCODE='42501';
  END IF;
  IF v_invoice.status<>'draft' THEN RAISE EXCEPTION 'installment_schedule_requires_draft_invoice' USING ERRCODE='23514'; END IF;
  IF EXISTS(SELECT 1 FROM public.fee_invoice_installments WHERE invoice_id=p_invoice_id) THEN
    RAISE EXCEPTION 'installment_schedule_already_exists' USING ERRCODE='23505';
  END IF;
  IF p_installments IS NULL OR jsonb_typeof(p_installments) IS DISTINCT FROM 'array' OR v_invoice.total_minor<=0 THEN RAISE EXCEPTION 'installment_schedule_invalid' USING ERRCODE='22023'; END IF;
  v_count:=jsonb_array_length(p_installments);
  IF v_count<2 OR v_count>24 THEN RAISE EXCEPTION 'installment_count_out_of_range' USING ERRCODE='22023'; END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_installments)
  LOOP
    v_no:=NULLIF(v_item->>'installment_no','')::integer;
    v_amount:=NULLIF(v_item->>'amount_minor','')::bigint;
    v_due:=NULLIF(v_item->>'due_date','')::date;
    v_label:=COALESCE(NULLIF(btrim(v_item->>'label'),''),'Installment '||v_expected::text);
    IF v_no IS NULL OR v_no<>v_expected OR v_amount IS NULL OR v_amount<=0 OR v_due IS NULL
       OR (v_previous_due IS NOT NULL AND v_due<v_previous_due)
       OR length(v_label)>120 THEN
      RAISE EXCEPTION 'installment_schedule_invalid' USING ERRCODE='22023';
    END IF;
    v_sum:=v_sum+v_amount;
    INSERT INTO public.fee_invoice_installments(
      institution_id,branch_id,invoice_id,installment_no,label,amount_minor,due_date,created_by
    ) VALUES (
      v_invoice.institution_id,v_invoice.branch_id,p_invoice_id,v_no,v_label,v_amount,v_due,auth.uid()
    );
    v_previous_due:=v_due;
    v_expected:=v_expected+1;
  END LOOP;
  IF v_sum<>v_invoice.total_minor THEN
    RAISE EXCEPTION 'installment_amounts_must_equal_invoice_total' USING ERRCODE='23514';
  END IF;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_invoice.institution_id,v_invoice.branch_id,auth.uid(),'finance.installment_schedule.created','fee_invoices',p_invoice_id,gen_random_uuid(),'accepted');
  RETURN v_count;
END;
$$;

CREATE FUNCTION app_private.allocate_fee_receipt_installments()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_remaining bigint:=NEW.amount_minor;
  v_installment public.fee_invoice_installments%ROWTYPE;
  v_due bigint;
  v_apply bigint;
BEGIN
  IF NOT EXISTS(SELECT 1 FROM public.fee_invoice_installments WHERE invoice_id=NEW.invoice_id) THEN
    RETURN NEW;
  END IF;
  FOR v_installment IN
    SELECT * FROM public.fee_invoice_installments
    WHERE invoice_id=NEW.invoice_id AND status IN ('pending','partially_paid')
    ORDER BY installment_no FOR UPDATE
  LOOP
    EXIT WHEN v_remaining<=0;
    v_due:=v_installment.amount_minor-v_installment.paid_minor;
    v_apply:=LEAST(v_remaining,v_due);
    IF v_apply>0 THEN
      INSERT INTO public.fee_receipt_installment_allocations(
        institution_id,branch_id,invoice_id,receipt_id,installment_id,amount_minor
      ) VALUES(
        NEW.institution_id,NEW.branch_id,NEW.invoice_id,NEW.id,v_installment.id,v_apply
      );
      UPDATE public.fee_invoice_installments
      SET paid_minor=paid_minor+v_apply,
          status=CASE WHEN paid_minor+v_apply>=amount_minor THEN 'paid' ELSE 'partially_paid' END
      WHERE id=v_installment.id;
      v_remaining:=v_remaining-v_apply;
    END IF;
  END LOOP;
  IF v_remaining>0 THEN
    RAISE EXCEPTION 'receipt_exceeds_installment_schedule' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION app_private.allocate_fee_receipt_installments() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER fee_receipts_allocate_installments
AFTER INSERT ON public.fee_receipts
FOR EACH ROW EXECUTE FUNCTION app_private.allocate_fee_receipt_installments();

CREATE FUNCTION public.request_fee_refund(
  p_invoice_id uuid,p_amount_minor bigint,p_reason_code text,p_details text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_invoice public.fee_invoices%ROWTYPE;
  v_received bigint;
  v_processed bigint;
  v_reserved bigint;
  v_id uuid;
BEGIN
  SELECT * INTO v_invoice FROM public.fee_invoices WHERE id=p_invoice_id FOR UPDATE;
  IF NOT FOUND OR NOT app_private.actor_has_role(v_invoice.institution_id,v_invoice.branch_id,ARRAY['admin','finance']::public.app_role[]) THEN
    RAISE EXCEPTION 'finance_or_administrator_required' USING ERRCODE='42501';
  END IF;
  IF v_invoice.status NOT IN ('paid','partially_paid') THEN RAISE EXCEPTION 'invoice_not_refundable' USING ERRCODE='23514'; END IF;
  IF p_amount_minor IS NULL OR p_amount_minor<=0 OR p_reason_code !~ '^[a-z0-9_]{1,64}
     OR (p_details IS NOT NULL AND length(p_details)>2000) THEN
    RAISE EXCEPTION 'refund_request_invalid' USING ERRCODE='22023';
  END IF;
  SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_received
  FROM public.fee_receipts WHERE invoice_id=p_invoice_id AND status='recorded';
  SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_processed
  FROM public.fee_refund_requests WHERE invoice_id=p_invoice_id AND status='processed';
  SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_reserved
  FROM public.fee_refund_requests WHERE invoice_id=p_invoice_id AND status IN ('requested','approved');
  IF p_amount_minor>v_received-v_processed-v_reserved THEN
    RAISE EXCEPTION 'refund_exceeds_available_receipts' USING ERRCODE='23514';
  END IF;
  INSERT INTO public.fee_refund_requests(
    institution_id,branch_id,invoice_id,amount_minor,currency,reason_code,details,requested_by
  ) VALUES(
    v_invoice.institution_id,v_invoice.branch_id,p_invoice_id,p_amount_minor,v_invoice.currency,p_reason_code,p_details,auth.uid()
  ) RETURNING id INTO v_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_invoice.institution_id,v_invoice.branch_id,auth.uid(),'finance.refund.requested','fee_refund_requests',v_id,gen_random_uuid(),'accepted');
  RETURN v_id;
END;
$$;

CREATE FUNCTION public.decide_fee_refund(p_refund_request_id uuid,p_approve boolean,p_reason_code text)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_refund public.fee_refund_requests%ROWTYPE;
  v_invoice public.fee_invoices%ROWTYPE;
  v_received bigint;
  v_processed bigint;
  v_reserved bigint;
  v_status text;
BEGIN
  SELECT * INTO v_refund FROM public.fee_refund_requests WHERE id=p_refund_request_id FOR UPDATE;
  IF NOT FOUND OR NOT app_private.actor_has_role(v_refund.institution_id,v_refund.branch_id,ARRAY['admin','finance']::public.app_role[]) THEN
    RAISE EXCEPTION 'finance_or_administrator_required' USING ERRCODE='42501';
  END IF;
  IF v_refund.requested_by=auth.uid() THEN RAISE EXCEPTION 'refund_requester_cannot_approve' USING ERRCODE='42501'; END IF;
  IF v_refund.status<>'requested' THEN RAISE EXCEPTION 'refund_request_not_pending' USING ERRCODE='23514'; END IF;
  IF p_approve IS NULL OR p_reason_code IS NULL OR p_reason_code !~ '^[a-z0-9_]{1,64} RAISE EXCEPTION 'refund_decision_reason_required' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_invoice FROM public.fee_invoices WHERE id=v_refund.invoice_id FOR UPDATE;
  IF p_approve THEN
    SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_received FROM public.fee_receipts WHERE invoice_id=v_refund.invoice_id AND status='recorded';
    SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_processed FROM public.fee_refund_requests WHERE invoice_id=v_refund.invoice_id AND status='processed';
    SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_reserved FROM public.fee_refund_requests WHERE invoice_id=v_refund.invoice_id AND status IN ('requested','approved') AND id<>p_refund_request_id;
    IF v_refund.amount_minor>v_received-v_processed-v_reserved THEN
      RAISE EXCEPTION 'refund_exceeds_available_receipts' USING ERRCODE='23514';
    END IF;
  END IF;
  v_status:=CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END;
  UPDATE public.fee_refund_requests
  SET status=v_status,approved_by=auth.uid(),decision_reason_code=p_reason_code,decided_at=statement_timestamp()
  WHERE id=p_refund_request_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code)
  VALUES(v_refund.institution_id,v_refund.branch_id,auth.uid(),'finance.refund.'||v_status,'fee_refund_requests',p_refund_request_id,gen_random_uuid(),'accepted',p_reason_code);
  RETURN v_status;
END;
$$;

CREATE FUNCTION public.record_fee_refund(p_refund_request_id uuid,p_evidence_reference text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE v_refund public.fee_refund_requests%ROWTYPE;
BEGIN
  SELECT * INTO v_refund FROM public.fee_refund_requests WHERE id=p_refund_request_id FOR UPDATE;
  IF NOT FOUND OR NOT app_private.actor_has_role(v_refund.institution_id,v_refund.branch_id,ARRAY['admin','finance']::public.app_role[]) THEN
    RAISE EXCEPTION 'finance_or_administrator_required' USING ERRCODE='42501';
  END IF;
  IF v_refund.status<>'approved' THEN RAISE EXCEPTION 'refund_not_approved' USING ERRCODE='23514'; END IF;
  IF v_refund.requested_by=auth.uid() THEN RAISE EXCEPTION 'refund_requester_cannot_process' USING ERRCODE='42501'; END IF;
  IF length(btrim(COALESCE(p_evidence_reference,''))) NOT BETWEEN 1 AND 160 THEN
    RAISE EXCEPTION 'refund_evidence_reference_required' USING ERRCODE='22023';
  END IF;
  UPDATE public.fee_refund_requests
  SET status='processed',processed_by=auth.uid(),processed_at=statement_timestamp(),evidence_reference=btrim(p_evidence_reference)
  WHERE id=p_refund_request_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_refund.institution_id,v_refund.branch_id,auth.uid(),'finance.refund.processed','fee_refund_requests',p_refund_request_id,gen_random_uuid(),'accepted');
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.create_fee_invoice_installments(uuid,jsonb) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.request_fee_refund(uuid,bigint,text,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.decide_fee_refund(uuid,boolean,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.record_fee_refund(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.create_fee_invoice_installments(uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_fee_refund(uuid,bigint,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.decide_fee_refund(uuid,boolean,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_fee_refund(uuid,text) TO authenticated;

     OR (p_details IS NOT NULL AND length(p_details)>2000) THEN
    RAISE EXCEPTION 'refund_request_invalid' USING ERRCODE='22023';
  END IF;
  SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_received
  FROM public.fee_receipts WHERE invoice_id=p_invoice_id AND status='recorded';
  SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_processed
  FROM public.fee_refund_requests WHERE invoice_id=p_invoice_id AND status='processed';
  SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_reserved
  FROM public.fee_refund_requests WHERE invoice_id=p_invoice_id AND status IN ('requested','approved');
  IF p_amount_minor>v_received-v_processed-v_reserved THEN
    RAISE EXCEPTION 'refund_exceeds_available_receipts' USING ERRCODE='23514';
  END IF;
  INSERT INTO public.fee_refund_requests(
    institution_id,branch_id,invoice_id,amount_minor,currency,reason_code,details,requested_by
  ) VALUES(
    v_invoice.institution_id,v_invoice.branch_id,p_invoice_id,p_amount_minor,v_invoice.currency,p_reason_code,p_details,auth.uid()
  ) RETURNING id INTO v_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_invoice.institution_id,v_invoice.branch_id,auth.uid(),'finance.refund.requested','fee_refund_requests',v_id,gen_random_uuid(),'accepted');
  RETURN v_id;
END;
$$;

CREATE FUNCTION public.decide_fee_refund(p_refund_request_id uuid,p_approve boolean,p_reason_code text)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_refund public.fee_refund_requests%ROWTYPE;
  v_invoice public.fee_invoices%ROWTYPE;
  v_received bigint;
  v_processed bigint;
  v_reserved bigint;
  v_status text;
BEGIN
  SELECT * INTO v_refund FROM public.fee_refund_requests WHERE id=p_refund_request_id FOR UPDATE;
  IF NOT FOUND OR NOT app_private.actor_has_role(v_refund.institution_id,v_refund.branch_id,ARRAY['admin','finance']::public.app_role[]) THEN
    RAISE EXCEPTION 'finance_or_administrator_required' USING ERRCODE='42501';
  END IF;
  IF v_refund.requested_by=auth.uid() THEN RAISE EXCEPTION 'refund_requester_cannot_approve' USING ERRCODE='42501'; END IF;
  IF v_refund.status<>'requested' THEN RAISE EXCEPTION 'refund_request_not_pending' USING ERRCODE='23514'; END IF;
  IF p_reason_code !~ '^[a-z0-9_]{1,64}$' THEN RAISE EXCEPTION 'refund_decision_reason_required' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_invoice FROM public.fee_invoices WHERE id=v_refund.invoice_id FOR UPDATE;
  IF p_approve THEN
    SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_received FROM public.fee_receipts WHERE invoice_id=v_refund.invoice_id AND status='recorded';
    SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_processed FROM public.fee_refund_requests WHERE invoice_id=v_refund.invoice_id AND status='processed';
    SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_reserved FROM public.fee_refund_requests WHERE invoice_id=v_refund.invoice_id AND status IN ('requested','approved') AND id<>p_refund_request_id;
    IF v_refund.amount_minor>v_received-v_processed-v_reserved THEN
      RAISE EXCEPTION 'refund_exceeds_available_receipts' USING ERRCODE='23514';
    END IF;
  END IF;
  v_status:=CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END;
  UPDATE public.fee_refund_requests
  SET status=v_status,approved_by=auth.uid(),decision_reason_code=p_reason_code,decided_at=statement_timestamp()
  WHERE id=p_refund_request_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code)
  VALUES(v_refund.institution_id,v_refund.branch_id,auth.uid(),'finance.refund.'||v_status,'fee_refund_requests',p_refund_request_id,gen_random_uuid(),'accepted',p_reason_code);
  RETURN v_status;
END;
$$;

CREATE FUNCTION public.record_fee_refund(p_refund_request_id uuid,p_evidence_reference text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE v_refund public.fee_refund_requests%ROWTYPE;
BEGIN
  SELECT * INTO v_refund FROM public.fee_refund_requests WHERE id=p_refund_request_id FOR UPDATE;
  IF NOT FOUND OR NOT app_private.actor_has_role(v_refund.institution_id,v_refund.branch_id,ARRAY['admin','finance']::public.app_role[]) THEN
    RAISE EXCEPTION 'finance_or_administrator_required' USING ERRCODE='42501';
  END IF;
  IF v_refund.status<>'approved' THEN RAISE EXCEPTION 'refund_not_approved' USING ERRCODE='23514'; END IF;
  IF v_refund.requested_by=auth.uid() THEN RAISE EXCEPTION 'refund_requester_cannot_process' USING ERRCODE='42501'; END IF;
  IF length(btrim(COALESCE(p_evidence_reference,''))) NOT BETWEEN 1 AND 160 THEN
    RAISE EXCEPTION 'refund_evidence_reference_required' USING ERRCODE='22023';
  END IF;
  UPDATE public.fee_refund_requests
  SET status='processed',processed_by=auth.uid(),processed_at=statement_timestamp(),evidence_reference=btrim(p_evidence_reference)
  WHERE id=p_refund_request_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_refund.institution_id,v_refund.branch_id,auth.uid(),'finance.refund.processed','fee_refund_requests',p_refund_request_id,gen_random_uuid(),'accepted');
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.create_fee_invoice_installments(uuid,jsonb) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.request_fee_refund(uuid,bigint,text,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.decide_fee_refund(uuid,boolean,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.record_fee_refund(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.create_fee_invoice_installments(uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_fee_refund(uuid,bigint,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.decide_fee_refund(uuid,boolean,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_fee_refund(uuid,text) TO authenticated;
 THEN RAISE EXCEPTION 'refund_decision_reason_required' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_invoice FROM public.fee_invoices WHERE id=v_refund.invoice_id FOR UPDATE;
  IF p_approve THEN
    SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_received FROM public.fee_receipts WHERE invoice_id=v_refund.invoice_id AND status='recorded';
    SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_processed FROM public.fee_refund_requests WHERE invoice_id=v_refund.invoice_id AND status='processed';
    SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_reserved FROM public.fee_refund_requests WHERE invoice_id=v_refund.invoice_id AND status IN ('requested','approved') AND id<>p_refund_request_id;
    IF v_refund.amount_minor>v_received-v_processed-v_reserved THEN
      RAISE EXCEPTION 'refund_exceeds_available_receipts' USING ERRCODE='23514';
    END IF;
  END IF;
  v_status:=CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END;
  UPDATE public.fee_refund_requests
  SET status=v_status,approved_by=auth.uid(),decision_reason_code=p_reason_code,decided_at=statement_timestamp()
  WHERE id=p_refund_request_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code)
  VALUES(v_refund.institution_id,v_refund.branch_id,auth.uid(),'finance.refund.'||v_status,'fee_refund_requests',p_refund_request_id,gen_random_uuid(),'accepted',p_reason_code);
  RETURN v_status;
END;
$$;

CREATE FUNCTION public.record_fee_refund(p_refund_request_id uuid,p_evidence_reference text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE v_refund public.fee_refund_requests%ROWTYPE;
BEGIN
  SELECT * INTO v_refund FROM public.fee_refund_requests WHERE id=p_refund_request_id FOR UPDATE;
  IF NOT FOUND OR NOT app_private.actor_has_role(v_refund.institution_id,v_refund.branch_id,ARRAY['admin','finance']::public.app_role[]) THEN
    RAISE EXCEPTION 'finance_or_administrator_required' USING ERRCODE='42501';
  END IF;
  IF v_refund.status<>'approved' THEN RAISE EXCEPTION 'refund_not_approved' USING ERRCODE='23514'; END IF;
  IF v_refund.requested_by=auth.uid() THEN RAISE EXCEPTION 'refund_requester_cannot_process' USING ERRCODE='42501'; END IF;
  IF length(btrim(COALESCE(p_evidence_reference,''))) NOT BETWEEN 1 AND 160 THEN
    RAISE EXCEPTION 'refund_evidence_reference_required' USING ERRCODE='22023';
  END IF;
  UPDATE public.fee_refund_requests
  SET status='processed',processed_by=auth.uid(),processed_at=statement_timestamp(),evidence_reference=btrim(p_evidence_reference)
  WHERE id=p_refund_request_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_refund.institution_id,v_refund.branch_id,auth.uid(),'finance.refund.processed','fee_refund_requests',p_refund_request_id,gen_random_uuid(),'accepted');
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.create_fee_invoice_installments(uuid,jsonb) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.request_fee_refund(uuid,bigint,text,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.decide_fee_refund(uuid,boolean,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.record_fee_refund(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.create_fee_invoice_installments(uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_fee_refund(uuid,bigint,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.decide_fee_refund(uuid,boolean,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_fee_refund(uuid,text) TO authenticated;

     OR (p_details IS NOT NULL AND length(p_details)>2000) THEN
    RAISE EXCEPTION 'refund_request_invalid' USING ERRCODE='22023';
  END IF;
  SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_received
  FROM public.fee_receipts WHERE invoice_id=p_invoice_id AND status='recorded';
  SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_processed
  FROM public.fee_refund_requests WHERE invoice_id=p_invoice_id AND status='processed';
  SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_reserved
  FROM public.fee_refund_requests WHERE invoice_id=p_invoice_id AND status IN ('requested','approved');
  IF p_amount_minor>v_received-v_processed-v_reserved THEN
    RAISE EXCEPTION 'refund_exceeds_available_receipts' USING ERRCODE='23514';
  END IF;
  INSERT INTO public.fee_refund_requests(
    institution_id,branch_id,invoice_id,amount_minor,currency,reason_code,details,requested_by
  ) VALUES(
    v_invoice.institution_id,v_invoice.branch_id,p_invoice_id,p_amount_minor,v_invoice.currency,p_reason_code,p_details,auth.uid()
  ) RETURNING id INTO v_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_invoice.institution_id,v_invoice.branch_id,auth.uid(),'finance.refund.requested','fee_refund_requests',v_id,gen_random_uuid(),'accepted');
  RETURN v_id;
END;
$$;

CREATE FUNCTION public.decide_fee_refund(p_refund_request_id uuid,p_approve boolean,p_reason_code text)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_refund public.fee_refund_requests%ROWTYPE;
  v_invoice public.fee_invoices%ROWTYPE;
  v_received bigint;
  v_processed bigint;
  v_reserved bigint;
  v_status text;
BEGIN
  SELECT * INTO v_refund FROM public.fee_refund_requests WHERE id=p_refund_request_id FOR UPDATE;
  IF NOT FOUND OR NOT app_private.actor_has_role(v_refund.institution_id,v_refund.branch_id,ARRAY['admin','finance']::public.app_role[]) THEN
    RAISE EXCEPTION 'finance_or_administrator_required' USING ERRCODE='42501';
  END IF;
  IF v_refund.requested_by=auth.uid() THEN RAISE EXCEPTION 'refund_requester_cannot_approve' USING ERRCODE='42501'; END IF;
  IF v_refund.status<>'requested' THEN RAISE EXCEPTION 'refund_request_not_pending' USING ERRCODE='23514'; END IF;
  IF p_reason_code !~ '^[a-z0-9_]{1,64}$' THEN RAISE EXCEPTION 'refund_decision_reason_required' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_invoice FROM public.fee_invoices WHERE id=v_refund.invoice_id FOR UPDATE;
  IF p_approve THEN
    SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_received FROM public.fee_receipts WHERE invoice_id=v_refund.invoice_id AND status='recorded';
    SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_processed FROM public.fee_refund_requests WHERE invoice_id=v_refund.invoice_id AND status='processed';
    SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_reserved FROM public.fee_refund_requests WHERE invoice_id=v_refund.invoice_id AND status IN ('requested','approved') AND id<>p_refund_request_id;
    IF v_refund.amount_minor>v_received-v_processed-v_reserved THEN
      RAISE EXCEPTION 'refund_exceeds_available_receipts' USING ERRCODE='23514';
    END IF;
  END IF;
  v_status:=CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END;
  UPDATE public.fee_refund_requests
  SET status=v_status,approved_by=auth.uid(),decision_reason_code=p_reason_code,decided_at=statement_timestamp()
  WHERE id=p_refund_request_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome,reason_code)
  VALUES(v_refund.institution_id,v_refund.branch_id,auth.uid(),'finance.refund.'||v_status,'fee_refund_requests',p_refund_request_id,gen_random_uuid(),'accepted',p_reason_code);
  RETURN v_status;
END;
$$;

CREATE FUNCTION public.record_fee_refund(p_refund_request_id uuid,p_evidence_reference text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE v_refund public.fee_refund_requests%ROWTYPE;
BEGIN
  SELECT * INTO v_refund FROM public.fee_refund_requests WHERE id=p_refund_request_id FOR UPDATE;
  IF NOT FOUND OR NOT app_private.actor_has_role(v_refund.institution_id,v_refund.branch_id,ARRAY['admin','finance']::public.app_role[]) THEN
    RAISE EXCEPTION 'finance_or_administrator_required' USING ERRCODE='42501';
  END IF;
  IF v_refund.status<>'approved' THEN RAISE EXCEPTION 'refund_not_approved' USING ERRCODE='23514'; END IF;
  IF v_refund.requested_by=auth.uid() THEN RAISE EXCEPTION 'refund_requester_cannot_process' USING ERRCODE='42501'; END IF;
  IF length(btrim(COALESCE(p_evidence_reference,''))) NOT BETWEEN 1 AND 160 THEN
    RAISE EXCEPTION 'refund_evidence_reference_required' USING ERRCODE='22023';
  END IF;
  UPDATE public.fee_refund_requests
  SET status='processed',processed_by=auth.uid(),processed_at=statement_timestamp(),evidence_reference=btrim(p_evidence_reference)
  WHERE id=p_refund_request_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_refund.institution_id,v_refund.branch_id,auth.uid(),'finance.refund.processed','fee_refund_requests',p_refund_request_id,gen_random_uuid(),'accepted');
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.create_fee_invoice_installments(uuid,jsonb) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.request_fee_refund(uuid,bigint,text,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.decide_fee_refund(uuid,boolean,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.record_fee_refund(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.create_fee_invoice_installments(uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_fee_refund(uuid,bigint,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.decide_fee_refund(uuid,boolean,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_fee_refund(uuid,text) TO authenticated;
