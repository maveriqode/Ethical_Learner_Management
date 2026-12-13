-- Compatibility marker for the staging migration applied through Supabase's
-- hosted migration API. That API recorded version 20261213182719 before the
-- later-dated onboarding table migration. On a clean local reset the table
-- does not exist yet, so the canonical, dependency-ordered implementation is
-- applied by 20261217090000_reactivate_revoked_initial_admin_membership.sql.
-- The hosted staging project already has the canonical function body.
SELECT 1;
