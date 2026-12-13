-- Serialize manual refund processing with invoice-level refund reservations.
-- Processing now locks the invoice after locking the refund row, matching the
-- request/decision workflows and preventing concurrent refund reservations from
-- overlooking a refund while it transitions from approved to processed.

CREATE OR REPLACE FUNCTION public.record_fee_refund(
  p_refund_request_id uuid,
  p_evidence_reference text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_refund public.fee_refund_requests%ROWTYPE;
BEGIN
  SELECT * INTO v_refund
  FROM public.fee_refund_requests
  WHERE id=p_refund_request_id
  FOR UPDATE;

  IF NOT FOUND OR NOT app_private.actor_has_role(
    v_refund.institution_id,
    v_refund.branch_id,
    ARRAY['admin','finance']::public.app_role[]
  ) THEN
    RAISE EXCEPTION 'finance_or_administrator_required' USING ERRCODE='42501';
  END IF;

  PERFORM 1
  FROM public.fee_invoices
  WHERE id=v_refund.invoice_id
    AND institution_id=v_refund.institution_id
    AND branch_id=v_refund.branch_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'invoice_not_found' USING ERRCODE='23503';
  END IF;

  IF v_refund.status<>'approved' THEN
    RAISE EXCEPTION 'refund_not_approved' USING ERRCODE='23514';
  END IF;
  IF v_refund.requested_by=auth.uid() THEN
    RAISE EXCEPTION 'refund_requester_cannot_process' USING ERRCODE='42501';
  END IF;
  IF length(btrim(COALESCE(p_evidence_reference,''))) NOT BETWEEN 1 AND 160 THEN
    RAISE EXCEPTION 'refund_evidence_reference_required' USING ERRCODE='22023';
  END IF;

  UPDATE public.fee_refund_requests
  SET status='processed',
      processed_by=auth.uid(),
      processed_at=statement_timestamp(),
      evidence_reference=btrim(p_evidence_reference)
  WHERE id=p_refund_request_id;

  INSERT INTO public.audit_events(
    institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome
  )
  VALUES(
    v_refund.institution_id,v_refund.branch_id,auth.uid(),
    'finance.refund.processed','fee_refund_requests',p_refund_request_id,
    gen_random_uuid(),'accepted'
  );

  RETURN true;
END;
$$;
