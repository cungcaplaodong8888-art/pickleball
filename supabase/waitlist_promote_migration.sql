-- Migration: Waitlist Auto-Promote & Stale Timeout Support
-- Date: 2026-04-18
-- Safe to run multiple times (idempotent)

-- 1. Add joined_at timestamp to match_players
ALTER TABLE match_players ADD COLUMN IF NOT EXISTS joined_at TIMESTAMPTZ DEFAULT NOW();

-- Backfill existing rows with a reasonable default (match creation time or NOW)
UPDATE match_players SET joined_at = NOW() WHERE joined_at IS NULL;

-- 2. RPC: promote_waitlist_slot
-- Called from Flutter after a slot is freed (leave, timeout, reject)
-- Atomically promotes the first waitlist user to the lowest free main slot.
CREATE OR REPLACE FUNCTION promote_waitlist_slot(p_match_id UUID)
RETURNS TEXT AS $$
DECLARE
    v_capacity INT;
    v_main_count INT;
    v_next_slot INT := NULL;
    v_waitlist_user UUID;
    i INT;
BEGIN
    -- Get match capacity
    SELECT capacity INTO v_capacity FROM matches WHERE id = p_match_id FOR UPDATE;

    IF v_capacity IS NULL THEN
        RETURN 'match_not_found';
    END IF;

    -- Count current main players
    SELECT COUNT(*) INTO v_main_count
    FROM match_players
    WHERE match_id = p_match_id AND status = 'main';

    -- If still full, do nothing
    IF v_main_count >= v_capacity THEN
        RETURN 'still_full';
    END IF;

    -- Find lowest free slot number
    FOR i IN 1..v_capacity LOOP
        IF NOT EXISTS (
            SELECT 1 FROM match_players
            WHERE match_id = p_match_id AND slot_number = i
        ) THEN
            v_next_slot := i;
            EXIT;
        END IF;
    END LOOP;

    IF v_next_slot IS NULL THEN
        RETURN 'no_free_slot';
    END IF;

    -- Get first waitlist user (FIFO by joined_at)
    SELECT user_id INTO v_waitlist_user
    FROM match_players
    WHERE match_id = p_match_id AND status = 'waitlist'
    ORDER BY joined_at ASC
    LIMIT 1;

    IF v_waitlist_user IS NULL THEN
        RETURN 'no_waitlist';
    END IF;

    -- Promote: update status and assign slot_number
    UPDATE match_players
    SET status = 'main', slot_number = v_next_slot
    WHERE match_id = p_match_id AND user_id = v_waitlist_user AND status = 'waitlist';

    -- Re-open match if it was marked full
    UPDATE matches
    SET status = 'open'
    WHERE id = p_match_id AND status = 'full';

    RETURN v_waitlist_user::TEXT;

EXCEPTION WHEN unique_violation THEN
    -- Another concurrent promote beat us; safe to ignore
    RETURN 'conflict';
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
