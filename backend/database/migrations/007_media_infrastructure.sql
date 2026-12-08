
-- ============================================================
-- Migration 007: Media Infrastructure
-- ============================================================
-- media_assets.size_bytes:
-- Size of the permanent optimized/canonical media object.
--
-- original_size_bytes:
-- Size of the incoming source file. The source binary itself
-- is temporary and should be deleted after successful processing.
--
-- media_variants:
-- Persisted renditions. Never regenerate on every download.
--
-- media_upload_sessions:
-- Persistent resumable upload state.
-- ============================================================

ALTER TABLE public.media_assets
  ADD COLUMN IF NOT EXISTS storage_provider VARCHAR(30)
    NOT NULL DEFAULT 'local',
  ADD COLUMN IF NOT EXISTS original_size_bytes BIGINT,
  ADD COLUMN IF NOT EXISTS original_checksum_sha256 VARCHAR(64),
  ADD COLUMN IF NOT EXISTS visibility VARCHAR(20)
    NOT NULL DEFAULT 'private',
  ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'media_assets_storage_provider_check'
  ) THEN
    ALTER TABLE public.media_assets
      ADD CONSTRAINT media_assets_storage_provider_check
      CHECK (
        storage_provider IN ('local', 's3', 's3_compatible')
      );
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'media_assets_original_size_check'
  ) THEN
    ALTER TABLE public.media_assets
      ADD CONSTRAINT media_assets_original_size_check
      CHECK (
        original_size_bytes IS NULL OR original_size_bytes > 0
      );
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'media_assets_original_checksum_check'
  ) THEN
    ALTER TABLE public.media_assets
      ADD CONSTRAINT media_assets_original_checksum_check
      CHECK (
        original_checksum_sha256 IS NULL
        OR original_checksum_sha256 ~ '^[a-fA-F0-9]{64}$'
      );
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'media_assets_visibility_check'
  ) THEN
    ALTER TABLE public.media_assets
      ADD CONSTRAINT media_assets_visibility_check
      CHECK (visibility IN ('public', 'private'));
  END IF;
END
$$;

CREATE INDEX IF NOT EXISTS media_assets_active_owner_idx
  ON public.media_assets (
    uploaded_by_user_id,
    created_at DESC
  )
  WHERE deleted_at IS NULL;


-- ============================================================
-- Persisted media renditions
-- ============================================================

CREATE TABLE IF NOT EXISTS public.media_variants (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

  media_asset_id BIGINT NOT NULL
    REFERENCES public.media_assets(id)
    ON DELETE RESTRICT,

  variant_key VARCHAR(40) NOT NULL,

  storage_key TEXT NOT NULL UNIQUE,

  mime_type VARCHAR(100) NOT NULL,

  size_bytes BIGINT NOT NULL
    CHECK (size_bytes > 0),

  width INTEGER
    CHECK (width IS NULL OR width > 0),

  height INTEGER
    CHECK (height IS NULL OR height > 0),

  bitrate_kbps INTEGER
    CHECK (bitrate_kbps IS NULL OR bitrate_kbps > 0),

  checksum_sha256 VARCHAR(64)
    CHECK (
      checksum_sha256 IS NULL
      OR checksum_sha256 ~ '^[a-fA-F0-9]{64}$'
    ),

  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT media_variants_asset_key_unique
    UNIQUE (media_asset_id, variant_key)
);

CREATE INDEX IF NOT EXISTS media_variants_asset_idx
  ON public.media_variants (media_asset_id);


-- ============================================================
-- Resumable upload sessions
-- ============================================================

CREATE TABLE IF NOT EXISTS public.media_upload_sessions (
  session_key VARCHAR(64) PRIMARY KEY,

  uploaded_by_user_id BIGINT NOT NULL
    REFERENCES public.users(id)
    ON DELETE RESTRICT,

  media_type VARCHAR(20) NOT NULL
    CHECK (media_type IN ('image', 'video', 'audio')),

  original_filename VARCHAR(255),

  declared_mime_type VARCHAR(100) NOT NULL,

  expected_size_bytes BIGINT NOT NULL
    CHECK (expected_size_bytes > 0),

  received_size_bytes BIGINT NOT NULL DEFAULT 0
    CHECK (received_size_bytes >= 0),

  chunk_size_bytes INTEGER NOT NULL
    CHECK (chunk_size_bytes > 0),

  temporary_storage_key TEXT NOT NULL UNIQUE,

  expected_checksum_sha256 VARCHAR(64)
    CHECK (
      expected_checksum_sha256 IS NULL
      OR expected_checksum_sha256 ~ '^[a-fA-F0-9]{64}$'
    ),

  status VARCHAR(20) NOT NULL DEFAULT 'created'
    CHECK (
      status IN (
        'created',
        'uploading',
        'uploaded',
        'processing',
        'completed',
        'failed',
        'expired'
      )
    ),

  completed_media_asset_id BIGINT
    REFERENCES public.media_assets(id)
    ON DELETE RESTRICT,

  expires_at TIMESTAMPTZ NOT NULL,

  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

  updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT media_upload_received_not_over_expected
    CHECK (received_size_bytes <= expected_size_bytes),

  CONSTRAINT media_upload_completed_asset_check
    CHECK (
      (
        status = 'completed'
        AND completed_media_asset_id IS NOT NULL
      )
      OR
      (
        status <> 'completed'
        AND completed_media_asset_id IS NULL
      )
    )
);

CREATE INDEX IF NOT EXISTS media_upload_sessions_owner_idx
  ON public.media_upload_sessions (
    uploaded_by_user_id,
    created_at DESC
  );

CREATE INDEX IF NOT EXISTS media_upload_sessions_expiry_idx
  ON public.media_upload_sessions (expires_at)
  WHERE status IN (
    'created',
    'uploading',
    'uploaded',
    'processing'
  );

CREATE INDEX IF NOT EXISTS media_upload_sessions_status_idx
  ON public.media_upload_sessions (
    status,
    updated_at
  );
