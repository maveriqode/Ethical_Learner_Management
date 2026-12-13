-- Phase 1H: in-app announcement fan-out for active branch members.

ALTER TABLE public.user_notifications
  ADD COLUMN source_entity_id uuid;

CREATE UNIQUE INDEX user_notifications_announcement_recipient_key
ON public.user_notifications(recipient_user_id,source_entity_id)
WHERE source_entity_id IS NOT NULL;

CREATE FUNCTION app_private.fanout_announcement_notifications()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
  IF NEW.status='published'
    AND (OLD.status IS DISTINCT FROM NEW.status)
    AND (NEW.publish_at IS NULL OR NEW.publish_at<=statement_timestamp())
  THEN
    INSERT INTO public.user_notifications(
      institution_id,recipient_user_id,title,body,category,source_entity_id
    )
    SELECT DISTINCT NEW.institution_id,bm.user_id,NEW.title,NEW.body,'general',NEW.id
    FROM public.branch_memberships bm
    JOIN public.institution_memberships im
      ON im.id=bm.institution_membership_id
      AND im.institution_id=bm.institution_id
      AND im.user_id=bm.user_id
    JOIN public.role_assignments ra
      ON ra.user_id=bm.user_id
      AND ra.institution_id=bm.institution_id
      AND ra.institution_membership_id=im.id
      AND (ra.scope_type='institution' OR (ra.scope_type='branch' AND ra.branch_id=bm.branch_id))
    WHERE bm.institution_id=NEW.institution_id
      AND bm.branch_id=NEW.branch_id
      AND bm.status='active'
      AND im.status='active'
      AND ra.status='active'
      AND ra.starts_at<=statement_timestamp()
      AND (ra.ends_at IS NULL OR ra.ends_at>statement_timestamp())
      AND (
        NEW.audience='all'
        OR (NEW.audience='students' AND ra.role='student')
        OR (NEW.audience='mentors' AND ra.role='mentor')
        OR (NEW.audience='staff' AND ra.role IN ('admin','admissions','finance'))
      )
    ON CONFLICT (recipient_user_id,source_entity_id)
      WHERE source_entity_id IS NOT NULL DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION app_private.fanout_announcement_notifications() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER institution_announcement_fanout
AFTER UPDATE OF status ON public.institution_announcements
FOR EACH ROW EXECUTE FUNCTION app_private.fanout_announcement_notifications();
