
BEGIN;

CREATE TABLE public.media_processing_jobs (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    media_asset_id BIGINT NOT NULL
        REFERENCES public.media_assets(id) ON DELETE RESTRICT,

    status VARCHAR(20) NOT NULL DEFAULT 'pending',
    attempts INTEGER NOT NULL DEFAULT 0,
    max_attempts INTEGER NOT NULL DEFAULT 5,

    available_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    locked_by VARCHAR(120),
    locked_until TIMESTAMPTZ,

    last_error TEXT,
    completed_at TIMESTAMPTZ,

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT media_processing_jobs_status_check
        CHECK (status IN ('pending', 'processing', 'completed', 'failed')),

    CONSTRAINT media_processing_jobs_attempts_check
        CHECK (attempts >= 0 AND max_attempts > 0 AND attempts <= max_attempts),

    CONSTRAINT media_processing_jobs_lock_check
        CHECK (
            (
                status = 'processing'
                AND locked_by IS NOT NULL
                AND locked_until IS NOT NULL
            )
            OR
            (
                status <> 'processing'
                AND locked_by IS NULL
                AND locked_until IS NULL
            )
        ),

    CONSTRAINT media_processing_jobs_completed_check
        CHECK (
            (status = 'completed' AND completed_at IS NOT NULL)
            OR
            (status <> 'completed' AND completed_at IS NULL)
        ),

    CONSTRAINT media_processing_jobs_asset_unique
        UNIQUE (media_asset_id)
);

CREATE INDEX media_processing_jobs_pending_idx
    ON public.media_processing_jobs (available_at, created_at, id)
    WHERE status = 'pending';

CREATE INDEX media_processing_jobs_expired_lease_idx
    ON public.media_processing_jobs (locked_until, id)
    WHERE status = 'processing';

COMMIT;
