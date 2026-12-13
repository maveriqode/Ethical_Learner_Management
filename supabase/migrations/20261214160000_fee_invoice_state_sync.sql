-- Phase 1E.5: keep invoice state synchronized with the append-only receipt ledger.

CREATE OR REPLACE FUNCTION app_private.audit_fee_receipt_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_total bigint;
  v_recorded bigint;
BEGIN
  SELECT total_minor INTO v_total
  FROM public.fee_invoices
  WHERE id=NEW.invoice_id AND institution_id=NEW.institution_id AND branch_id=NEW.branch_id;

  SELECT COALESCE(sum(amount_minor),0)::bigint INTO v_recorded
  FROM public.fee_receipts
  WHERE invoice_id=NEW.invoice_id AND institution_id=NEW.institution_id
    AND branch_id=NEW.branch_id AND status='recorded';

  UPDATE public.fee_invoices
  SET status=CASE WHEN v_recorded>=v_total THEN 'paid' ELSE 'partially_paid' END,
      updated_at=statement_timestamp()
  WHERE id=NEW.invoice_id AND institution_id=NEW.institution_id AND branch_id=NEW.branch_id;

  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES (NEW.institution_id,NEW.branch_id,auth.uid(),'finance.receipt.recorded','fee_receipts',NEW.id,gen_random_uuid(),'accepted');
  RETURN NEW;
END;
$$;
