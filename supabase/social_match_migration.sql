-- 1. Updates to matches
ALTER TABLE matches ADD COLUMN IF NOT EXISTS capacity INT DEFAULT 2;
ALTER TABLE matches ADD COLUMN IF NOT EXISTS price_per_slot NUMERIC DEFAULT 0;

-- 2. Updates to match_players
ALTER TABLE match_players ADD COLUMN IF NOT EXISTS slot_number INT;
ALTER TABLE match_players ADD COLUMN IF NOT EXISTS status TEXT DEFAULT 'main';
ALTER TABLE match_players DROP CONSTRAINT IF EXISTS unique_match_slot;
ALTER TABLE match_players ADD CONSTRAINT unique_match_slot UNIQUE(match_id, slot_number);

-- We also make sure a user can't join the same match multiple times conceptually (unless intended). Let's prevent it:
ALTER TABLE match_players DROP CONSTRAINT IF EXISTS unique_user_per_match;
ALTER TABLE match_players ADD CONSTRAINT unique_user_per_match UNIQUE (match_id, user_id);

-- 3. The RPC function to atomically join and assign a slot
CREATE OR REPLACE FUNCTION join_social_match(p_match_id UUID, p_user_id UUID, p_slot_number INT)
RETURNS TEXT AS $$
DECLARE
    v_capacity INT;
    v_occupied INT;
    v_status TEXT;
BEGIN
    -- Get match capacity
    SELECT capacity INTO v_capacity FROM matches WHERE id = p_match_id;

    IF v_capacity IS NULL THEN
        RETURN 'Match not found';
    END IF;

    -- Check if the exact slot is already taken
    IF p_slot_number IS NOT NULL THEN
        IF EXISTS (SELECT 1 FROM match_players WHERE match_id = p_match_id AND slot_number = p_slot_number) THEN
            -- Slot taken, push to waitlist
            p_slot_number := NULL;
        END IF;
    END IF;

    -- If the requested slot was taken OR not provided, check if ANY slot is free
    IF p_slot_number IS NULL THEN
        -- Find how many main slots are occupied
        SELECT COUNT(*) INTO v_occupied FROM match_players WHERE match_id = p_match_id AND status = 'main';

        IF v_occupied >= v_capacity THEN
            -- Court is full, force waitlist
            v_status := 'waitlist';
        ELSE
            -- Find first available slot (1 to v_capacity)
            -- This is a naive loop, but max capacity is just 4.
            v_status := 'main';
            FOR i IN 1..v_capacity LOOP
                IF NOT EXISTS (SELECT 1 FROM match_players WHERE match_id = p_match_id AND slot_number = i) THEN
                    p_slot_number := i;
                    EXIT;
                END IF;
            END LOOP;
        END IF;
    ELSE
        -- The slot they explicitly wanted is free
        v_status := 'main';
    END IF;

    -- Attempt to insert
    INSERT INTO match_players (match_id, user_id, slot_number, status)
    VALUES (p_match_id, p_user_id, p_slot_number, v_status);

    RETURN v_status;

EXCEPTION WHEN unique_violation THEN
    -- If two requests tried to take the EXACT same slot at the exact millisecond, 
    -- the UNIQUE(match_id, slot_number) constraint throws this.
    -- We catch it and fallback to waitlist logic or just return an error so the app retries.
    RETURN 'slot_conflict';
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;


-- 4. RLS on owner_wallets (Bank details)
-- Ensure only participants of the match can SELECT owner_wallets.
-- And of course, the owner themselves always can.
ALTER TABLE owner_wallets ENABLE ROW LEVEL SECURITY;

CREATE POLICY "owner_can_manage_own_wallet"
ON owner_wallets
FOR ALL
USING (user_id = auth.uid());

CREATE POLICY "participant_can_view_bank"
ON owner_wallets
FOR SELECT
USING (
  EXISTS (
    SELECT 1 FROM match_players mp
    JOIN matches m ON mp.match_id = m.id
    WHERE m.host_id = owner_wallets.user_id 
    AND mp.user_id = auth.uid()
  )
);
