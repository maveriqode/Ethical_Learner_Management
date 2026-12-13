-- Stable, non-secret Login ID alias for institution users.
CREATE TABLE IF NOT EXISTS app_private.user_login_ids (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE RESTRICT,
  login_id text NOT NULL UNIQUE CHECK (login_id ~ '^EL-[A-F0-9]{12}$'),
  created_at timestamptz NOT NULL DEFAULT now()
);
REVOKE ALL ON TABLE app_private.user_login_ids FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA app_private TO authenticated;
GRANT SELECT ON TABLE app_private.user_login_ids TO authenticated;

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

DROP TRIGGER IF EXISTS role_assignments_ensure_login_id ON public.role_assignments;
CREATE TRIGGER role_assignments_ensure_login_id
AFTER INSERT OR UPDATE OF status, starts_at ON public.role_assignments
FOR EACH ROW EXECUTE FUNCTION app_private.ensure_user_login_id();
