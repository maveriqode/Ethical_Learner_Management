-- Hosted staging migration-history compatibility marker.
-- The Supabase migration API recorded the guarded direct-student admission RPC
-- under version 20261213192302 after the academic schema was already present.
-- Keep this early-version file DDL-free so a clean local reset can create the
-- academic tables first. The canonical, replay-safe DDL lives in
-- 20261218100000_direct_student_admission_enrollment.sql.
select 1;
