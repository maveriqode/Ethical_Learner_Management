-- Restore schema namespace access for authenticated RLS policy evaluation.
-- app_private tables and helper functions remain individually privilege-restricted.
GRANT USAGE ON SCHEMA app_private TO authenticated;
