-- Phase 1E.4: enforce invoice/receipt ledger integrity under concurrent receipt writes.

CREATE FUNCTION app_private.guard_fee_receipt_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
  v_total bigint;
  v_currency text;
  v_status text;
  v_recorded bigint;
BEGIN
  SELECT total_minor,currency,status
    INTO v_total,v_currency,v_status
  FROM public.fee_invoices
  WHERE id=NEW.invoice_id
    AND institution_id=NEW.institution_id
    AND branch_id=NEW.branch_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'invoice_not_found' USING ERRCODE='23503';
  END IF;
  IF v_status NOT IN ('issued','partially_paid') THEN
    RAISE EXCEPTION 'invoice_not_payable' USING ERRCODE='23514';
  END IF;
  IF NEW.currency::text <> v_currency::text THEN
    RAISE EXCEPTION 'receipt_currency_mismatch' USING ERRCODE='23514';
  END IF;
  IF NEW.status <> 'recorded' THEN
    RAISE EXCEPTION 'receipt_must_start_recorded' USING ERRCODE='23514';
  END IF;

  SELECT COALESCE(sum(amount_minor),0)::bigint
    INTO v_recorded
  FROM public.fee_receipts
  WHERE invoice_id=NEW.invoice_id
    AND institution_id=NEW.institution_id
    AND branch_id=NEW.branch_id
    AND status='recorded';

  IF v_recorded + NEW.amount_minor > v_total THEN
    RAISE EXCEPTION 'receipt_exceeds_invoice_balance' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION app_private.guard_fee_receipt_insert() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER fee_receipts_balance_guard
BEFORE INSERT ON public.fee_receipts
FOR EACH ROW EXECUTE FUNCTION app_private.guard_fee_receipt_insert();

CREATE FUNCTION app_private.audit_fee_receipt_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
  INSERT INTO public.audit_events(institution_id,branch_id,actor_user_id,action,entity_type,entity_id,request_id,outcome)
  VALUES (NEW.institution_id,NEW.branch_id,auth.uid(),'finance.receipt.recorded','fee_receipts',NEW.id,gen_random_uuid(),'accepted');
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION app_private.audit_fee_receipt_insert() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER fee_receipts_audit
AFTER INSERT ON public.fee_receipts
FOR EACH ROW EXECUTE FUNCTION app_private.audit_fee_receipt_insert();
