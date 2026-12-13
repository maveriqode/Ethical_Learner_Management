-- Manual receipt ledger is append-only for authenticated Data API clients.
-- Revoke any inherited/default table grants, then restore only the intended read/insert surface.
REVOKE ALL ON TABLE public.fee_receipts FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON TABLE public.fee_receipts TO authenticated;
