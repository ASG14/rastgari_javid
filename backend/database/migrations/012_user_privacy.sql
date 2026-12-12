
-- ============================================================
-- Migration 012: User privacy settings
-- ============================================================

ALTER TABLE public.users
  ADD COLUMN IF NOT EXISTS is_private BOOLEAN NOT NULL DEFAULT FALSE;
