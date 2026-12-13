-- Username-based sign-in identifiers. Auth remains Supabase Auth; the ID is only a
-- private login alias and never grants a role or tenant membership.
CREATE TABLE IF NOT EXISTS app_private.user_login_ids (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE RESTRICT,
  login_id text NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT user_login_ids_format CHECK (login_id ~ '^EL-[A-F0-9]{12}$')
);
ALTER TABLE app_private.user_login_ids ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON app_private.user_login_ids FROM PUBLIC, anon, authenticated, service_role;
GRANT USAGE ON SCHEMA app_private TO service_role;

CREATE OR REPLACE FUNCTION app_private.ensure_user_login_id()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, app_private, public, pg_temp
AS $$
DECLARE
  v_login_id text;
BEGIN
  IF NEW.status <> 'active' OR NEW.starts_at > statement_timestamp() THEN
    RETURN NEW;
  END IF;
  IF EXISTS (SELECT 1 FROM app_private.user_login_ids WHERE user_id = NEW.user_id) THEN
    RETURN NEW;
  END IF;
  LOOP
    v_login_id := 'EL-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12));
    BEGIN
      INSERT INTO app_private.user_login_ids(user_id, login_id)
      VALUES (NEW.user_id, v_login_id)
      ON CONFLICT (user_id) DO NOTHING;
      EXIT;
    EXCEPTION WHEN unique_violation THEN
      -- Retry the extremely unlikely globally-colliding identifier.
    END;
    EXIT WHEN EXISTS (SELECT 1 FROM app_private.user_login_ids WHERE user_id = NEW.user_id);
  END LOOP;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION app_private.ensure_user_login_id() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS role_assignments_ensure_login_id ON public.role_assignments;
CREATE TRIGGER role_assignments_ensure_login_id
AFTER INSERT OR UPDATE OF status, starts_at ON public.role_assignments
FOR EACH ROW EXECUTE FUNCTION app_private.ensure_user_login_id();

-- Backfill all already-active identities, including the platform super-admin.
INSERT INTO app_private.user_login_ids(user_id, login_id)
SELECT DISTINCT ra.user_id,
       'EL-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12))
FROM public.role_assignments ra
WHERE ra.status = 'active'
  AND ra.starts_at <= statement_timestamp()
ON CONFLICT (user_id) DO NOTHING;

-- A signed-in user can see only their own ID. It is not an authorization claim.
CREATE OR REPLACE FUNCTION public.get_my_login_id()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, app_private, auth, pg_temp
AS $$
  SELECT l.login_id
  FROM app_private.user_login_ids l
  WHERE l.user_id = (SELECT auth.uid())
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.get_my_login_id() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_login_id() TO authenticated;

-- Only the server-side login Edge Function's service-role client may resolve
-- an ID to its private Auth email. No browser role can enumerate identities.
CREATE OR REPLACE FUNCTION public.resolve_login_email(p_login_id text)
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, app_private, auth, pg_temp
AS $$
  SELECT u.email
  FROM app_private.user_login_ids l
  JOIN auth.users u ON u.id = l.user_id
  WHERE l.login_id = upper(btrim(p_login_id))
    AND u.email_confirmed_at IS NOT NULL
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.resolve_login_email(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_login_email(text) TO service_role;

COMMENT ON TABLE app_private.user_login_ids IS
  'Private login aliases. Never expose mappings or use them for authorization; Supabase Auth verifies passwords and RLS enforces access.';
