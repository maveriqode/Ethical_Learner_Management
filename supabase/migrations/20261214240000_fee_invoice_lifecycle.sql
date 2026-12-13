-- Phase 1J: finance-controlled invoice issue and void lifecycle.

CREATE FUNCTION public.issue_fee_invoice(p_invoice_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_institution_id uuid;
  v_branch_id uuid;
  v_status text;
BEGIN
  SELECT institution_id,branch_id,status INTO v_institution_id,v_branch_id,v_status
  FROM public.fee_invoices WHERE id=p_invoice_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'invoice_not_found' USING ERRCODE='23503'; END IF;
  IF NOT app_private.actor_has_role(v_institution_id,v_branch_id,ARRAY['admin','finance']::public.app_role[]) THEN
    RAISE EXCEPTION 'finance_or_administrator_required' USING ERRCODE='42501';
  END IF;
  IF v_status<>'draft' THEN RAISE EXCEPTION 'invoice_not_in_draft' USING ERRCODE='23514'; END IF;
  UPDATE public.fee_invoices SET status='issued',updated_at=statement_timestamp() WHERE id=p_invoice_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_institution_id,v_branch_id,auth.uid(),'finance.invoice.issued','fee_invoices',p_invoice_id,gen_random_uuid(),'accepted');
  RETURN true;
END;
$$;

CREATE FUNCTION public.void_fee_invoice(p_invoice_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_institution_id uuid;
  v_branch_id uuid;
  v_status text;
BEGIN
  SELECT institution_id,branch_id,status INTO v_institution_id,v_branch_id,v_status
  FROM public.fee_invoices WHERE id=p_invoice_id FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;
  IF NOT app_private.actor_has_role(v_institution_id,v_branch_id,ARRAY['admin','finance']::public.app_role[]) THEN
    RAISE EXCEPTION 'finance_or_administrator_required' USING ERRCODE='42501';
  END IF;
  IF v_status NOT IN ('draft','issued') THEN RAISE EXCEPTION 'invoice_cannot_be_voided' USING ERRCODE='23514'; END IF;
  IF EXISTS (SELECT 1 FROM public.fee_receipts WHERE invoice_id=p_invoice_id AND status='recorded') THEN
    RAISE EXCEPTION 'invoice_has_recorded_receipts' USING ERRCODE='23514';
  END IF;
  UPDATE public.fee_invoices SET status='void',updated_at=statement_timestamp() WHERE id=p_invoice_id;
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES(v_institution_id,v_branch_id,auth.uid(),'finance.invoice.voided','fee_invoices',p_invoice_id,gen_random_uuid(),'accepted');
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.issue_fee_invoice(uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.void_fee_invoice(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.issue_fee_invoice(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.void_fee_invoice(uuid) TO authenticated;
