
-- ============================================================
-- Migration 011: User avatar media assets
-- ============================================================

ALTER TABLE public.users
  ADD COLUMN IF NOT EXISTS avatar_media_asset_id BIGINT;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'users_avatar_media_asset_fk'
  ) THEN
    ALTER TABLE public.users
      ADD CONSTRAINT users_avatar_media_asset_fk
      FOREIGN KEY (avatar_media_asset_id)
      REFERENCES public.media_assets(id)
      ON DELETE RESTRICT;
  END IF;
END
$$;

CREATE INDEX IF NOT EXISTS users_avatar_media_asset_idx
  ON public.users (avatar_media_asset_id)
  WHERE avatar_media_asset_id IS NOT NULL;
