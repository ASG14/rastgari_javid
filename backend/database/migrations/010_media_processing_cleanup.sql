
BEGIN;

ALTER TABLE public.media_processing_jobs
  ADD COLUMN IF NOT EXISTS cleanup_locked_by VARCHAR(120),
  ADD COLUMN IF NOT EXISTS cleanup_locked_until TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS cleanup_attempts INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS cleanup_available_at TIMESTAMPTZ
    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  ADD COLUMN IF NOT EXISTS cleanup_last_error TEXT,
  ADD COLUMN IF NOT EXISTS cleanup_completed_at TIMESTAMPTZ;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'media_processing_cleanup_attempts_check'
  ) THEN
    ALTER TABLE public.media_processing_jobs
      ADD CONSTRAINT media_processing_cleanup_attempts_check
      CHECK (cleanup_attempts >= 0);
  END IF;
END
$$;

CREATE INDEX IF NOT EXISTS media_processing_cleanup_available_idx
  ON public.media_processing_jobs (
    cleanup_available_at,
    updated_at,
    id
  )
  WHERE status = 'failed'
    AND cleanup_completed_at IS NULL;

COMMIT;
