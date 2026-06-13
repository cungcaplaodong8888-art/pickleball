-- Migration: Fix Slot Invariants and RPC Logic
-- Date: 2026-04-18
-- Targets: Correcting dirty data and ensuring future rows follow the invariant:
-- 1. main/pending_payment/confirmed => slot_number IS NOT NULL
-- 2. waitlist => slot_number IS NULL

-- 1. Repair Dirty Data
-- Move any row that claims to be main/confirmed but has no slot to the waitlist
UPDATE match_players
SET status = 'waitlist', slot_number = NULL
WHERE slot_number IS NULL 
AND status IN ('main', 'pending_payment', 'confirmed');

-- 2. Add Invariant Check Constraint
ALTER TABLE match_players DROP CONSTRAINT IF EXISTS check_slot_invariant;
ALTER TABLE match_players ADD CONSTRAINT check_slot_invariant CHECK (
    (status IN ('main', 'pending_payment', 'confirmed') AND slot_number IS NOT NULL)
    OR
    (status = 'waitlist' AND slot_number IS NULL)
);

-- 3. Corrected join_social_match RPC
CREATE OR REPLACE FUNCTION join_social_match(p_match_id UUID, p_user_id UUID, p_slot_number INT)
RETURNS TEXT AS $$
DECLARE
    v_capacity INT;
    v_occupied INT;
    v_status TEXT;
    v_target_slot INT;
BEGIN
    -- Atomic lock the match row
    SELECT capacity INTO v_capacity FROM matches WHERE id = p_match_id FOR UPDATE;
    IF v_capacity IS NULL THEN RETURN 'match_not_found'; END IF;

    -- [FIX] Count ALL players who occupy a slot (Strict Rule)
    SELECT COUNT(*) INTO v_occupied 
    FROM match_players 
    WHERE match_id = p_match_id 
    AND status IN ('main', 'pending_payment', 'confirmed')
    AND slot_number IS NOT NULL;

    v_target_slot := p_slot_number;

    -- [FIX] Check if specific slot is taken by an ACTIVE player
    IF v_target_slot IS NOT NULL THEN
        IF EXISTS (
            SELECT 1 FROM match_players 
            WHERE match_id = p_match_id 
            AND slot_number = v_target_slot
            AND status IN ('main', 'pending_payment', 'confirmed')
        ) THEN
            -- Slot taken, we will try to find another or go to waitlist
            v_target_slot := NULL;
        END IF;
    END IF;

    -- Auto-assignment or Waitlist logic
    IF v_target_slot IS NULL THEN
        IF v_occupied >= v_capacity THEN
            -- No main slots left
            v_status := 'waitlist';
            v_target_slot := NULL;
        ELSE
            -- Room exists, find first empty slot
            v_status := 'main';
            FOR i IN 1..v_capacity LOOP
                IF NOT EXISTS (
                    SELECT 1 FROM match_players 
                    WHERE match_id = p_match_id 
                    AND slot_number = i
                    AND status IN ('main', 'pending_payment', 'confirmed')
                ) THEN
                    v_target_slot := i;
                    EXIT;
                END IF;
            END LOOP;
            
            -- Safety fallback: if loop somehow failed to find a slot despite v_occupied < v_capacity
            IF v_target_slot IS NULL THEN
                v_status := 'waitlist';
            END IF;
        END IF;
    ELSE
        -- Specific slot requested was free
        v_status := 'main';
    END IF;

    -- Final Invariant Guard before Insert
    IF v_status != 'waitlist' AND v_target_slot IS NULL THEN
        v_status := 'waitlist';
    END IF;

    INSERT INTO match_players (match_id, user_id, slot_number, status, joined_at)
    VALUES (p_match_id, p_user_id, v_target_slot, v_status, NOW());

    RETURN v_status;

EXCEPTION WHEN unique_violation THEN
    -- Fallback for extremely tight race conditions on slot_number
    RETURN 'slot_conflict';
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 4. Corrected promote_waitlist_slot RPC
CREATE OR REPLACE FUNCTION promote_waitlist_slot(p_match_id UUID)
RETURNS TEXT AS $$
DECLARE
    v_capacity INT;
    v_occupied INT;
    v_next_slot INT := NULL;
    v_waitlist_user UUID;
BEGIN
    -- Atomic lock
    SELECT capacity INTO v_capacity FROM matches WHERE id = p_match_id FOR UPDATE;
    IF v_capacity IS NULL THEN RETURN 'match_not_found'; END IF;

    -- [FIX] Count ALL players occupying slots (Strict Rule)
    SELECT COUNT(*) INTO v_occupied
    FROM match_players
    WHERE match_id = p_match_id 
    AND status IN ('main', 'pending_payment', 'confirmed')
    AND slot_number IS NOT NULL;

    -- If no space, can't promote
    IF v_occupied >= v_capacity THEN
        RETURN 'still_full';
    END IF;

    -- [FIX] Find lowest free slot number among active slots
    FOR i IN 1..v_capacity LOOP
        IF NOT EXISTS (
            SELECT 1 FROM match_players 
            WHERE match_id = p_match_id 
            AND slot_number = i
            AND status IN ('main', 'pending_payment', 'confirmed')
        ) THEN
            v_next_slot := i;
            EXIT;
        END IF;
    END LOOP;

    IF v_next_slot IS NULL THEN
        RETURN 'no_free_slot';
    END IF;

    -- Get first waitlist user (FIFO)
    SELECT user_id INTO v_waitlist_user
    FROM match_players
    WHERE match_id = p_match_id AND status = 'waitlist'
    ORDER BY joined_at ASC
    LIMIT 1;

    IF v_waitlist_user IS NULL THEN
        RETURN 'no_waitlist';
    END IF;

    -- Promote: update status and assign slot_number atomically
    UPDATE match_players
    SET status = 'main', slot_number = v_next_slot
    WHERE match_id = p_match_id AND user_id = v_waitlist_user AND status = 'waitlist';

    -- Mark match as open if it was full
    UPDATE matches SET status = 'open' WHERE id = p_match_id AND status = 'full';

    RETURN v_waitlist_user::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
