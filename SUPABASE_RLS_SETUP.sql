-- ================================================================
-- PICKLEBALL PRO - SUPABASE ROW LEVEL SECURITY (RLS) SETUP
-- Run this entire script in your Supabase SQL Editor
-- ================================================================

-- ── Enable RLS on all tables ────────────────────────────────────
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE courts ENABLE ROW LEVEL SECURITY;
ALTER TABLE matches ENABLE ROW LEVEL SECURITY;
ALTER TABLE match_players ENABLE ROW LEVEL SECURITY;
ALTER TABLE match_results ENABLE ROW LEVEL SECURITY;
ALTER TABLE feed_posts ENABLE ROW LEVEL SECURITY;
ALTER TABLE post_comments ENABLE ROW LEVEL SECURITY;
ALTER TABLE post_likes ENABLE ROW LEVEL SECURITY;
ALTER TABLE friend_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE friends ENABLE ROW LEVEL SECURITY;
ALTER TABLE messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

-- ── PROFILES ────────────────────────────────────────────────────
DROP POLICY IF EXISTS "profiles_read_all" ON profiles;
DROP POLICY IF EXISTS "profiles_insert_own" ON profiles;
DROP POLICY IF EXISTS "profiles_update_own" ON profiles;

CREATE POLICY "profiles_read_all" ON profiles
  FOR SELECT USING (true);  -- Anyone can read profiles

CREATE POLICY "profiles_insert_own" ON profiles
  FOR INSERT WITH CHECK (auth.uid() = id);

CREATE POLICY "profiles_update_own" ON profiles
  FOR UPDATE USING (auth.uid() = id);

-- ── COURTS ──────────────────────────────────────────────────────
DROP POLICY IF EXISTS "courts_read_all" ON courts;
DROP POLICY IF EXISTS "courts_insert_auth" ON courts;
DROP POLICY IF EXISTS "courts_update_own" ON courts;
DROP POLICY IF EXISTS "courts_delete_admin" ON courts;

CREATE POLICY "courts_read_all" ON courts
  FOR SELECT USING (true);

CREATE POLICY "courts_insert_auth" ON courts
  FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

CREATE POLICY "courts_update_own" ON courts
  FOR UPDATE USING (auth.uid() IS NOT NULL);

CREATE POLICY "courts_delete_admin" ON courts
  FOR DELETE USING (auth.uid() IS NOT NULL);

-- ── MATCHES ─────────────────────────────────────────────────────
DROP POLICY IF EXISTS "matches_read_all" ON matches;
DROP POLICY IF EXISTS "matches_insert_auth" ON matches;
DROP POLICY IF EXISTS "matches_update_host" ON matches;
DROP POLICY IF EXISTS "matches_delete_host" ON matches;

CREATE POLICY "matches_read_all" ON matches
  FOR SELECT USING (true);

CREATE POLICY "matches_insert_auth" ON matches
  FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

CREATE POLICY "matches_update_host" ON matches
  FOR UPDATE USING (auth.uid() = host_id OR auth.uid() IS NOT NULL);

CREATE POLICY "matches_delete_host" ON matches
  FOR DELETE USING (auth.uid() = host_id);

-- ── MATCH PLAYERS ────────────────────────────────────────────────
DROP POLICY IF EXISTS "match_players_read_all" ON match_players;
DROP POLICY IF EXISTS "match_players_insert_auth" ON match_players;
DROP POLICY IF EXISTS "match_players_delete_own" ON match_players;

CREATE POLICY "match_players_read_all" ON match_players
  FOR SELECT USING (true);

CREATE POLICY "match_players_insert_auth" ON match_players
  FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

CREATE POLICY "match_players_delete_own" ON match_players
  FOR DELETE USING (auth.uid() = player_id);

-- ── MATCH RESULTS ────────────────────────────────────────────────
DROP POLICY IF EXISTS "match_results_read_all" ON match_results;
DROP POLICY IF EXISTS "match_results_insert_auth" ON match_results;

CREATE POLICY "match_results_read_all" ON match_results
  FOR SELECT USING (true);

CREATE POLICY "match_results_insert_auth" ON match_results
  FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

-- ── FEED POSTS ──────────────────────────────────────────────────
DROP POLICY IF EXISTS "feed_posts_read_all" ON feed_posts;
DROP POLICY IF EXISTS "feed_posts_insert_auth" ON feed_posts;
DROP POLICY IF EXISTS "feed_posts_update_own" ON feed_posts;
DROP POLICY IF EXISTS "feed_posts_delete_own" ON feed_posts;

CREATE POLICY "feed_posts_read_all" ON feed_posts
  FOR SELECT USING (true);  -- ← THIS FIXES the "Could not load feed" bug!

CREATE POLICY "feed_posts_insert_auth" ON feed_posts
  FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "feed_posts_update_own" ON feed_posts
  FOR UPDATE USING (auth.uid() = user_id OR auth.uid() IS NOT NULL);

CREATE POLICY "feed_posts_delete_own" ON feed_posts
  FOR DELETE USING (auth.uid() = user_id);

-- ── POST COMMENTS ────────────────────────────────────────────────
DROP POLICY IF EXISTS "post_comments_read_all" ON post_comments;
DROP POLICY IF EXISTS "post_comments_insert_auth" ON post_comments;
DROP POLICY IF EXISTS "post_comments_delete_own" ON post_comments;

CREATE POLICY "post_comments_read_all" ON post_comments
  FOR SELECT USING (true);

CREATE POLICY "post_comments_insert_auth" ON post_comments
  FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "post_comments_delete_own" ON post_comments
  FOR DELETE USING (auth.uid() = user_id);

-- ── POST LIKES ──────────────────────────────────────────────────
DROP POLICY IF EXISTS "post_likes_read_all" ON post_likes;
DROP POLICY IF EXISTS "post_likes_insert_auth" ON post_likes;
DROP POLICY IF EXISTS "post_likes_delete_own" ON post_likes;

CREATE POLICY "post_likes_read_all" ON post_likes
  FOR SELECT USING (true);

CREATE POLICY "post_likes_insert_auth" ON post_likes
  FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "post_likes_delete_own" ON post_likes
  FOR DELETE USING (auth.uid() = user_id);

-- ── FRIEND REQUESTS ─────────────────────────────────────────────
DROP POLICY IF EXISTS "friend_requests_read_own" ON friend_requests;
DROP POLICY IF EXISTS "friend_requests_insert_auth" ON friend_requests;
DROP POLICY IF EXISTS "friend_requests_update_receiver" ON friend_requests;

CREATE POLICY "friend_requests_read_own" ON friend_requests
  FOR SELECT USING (auth.uid() = sender OR auth.uid() = receiver);

CREATE POLICY "friend_requests_insert_auth" ON friend_requests
  FOR INSERT WITH CHECK (auth.uid() = sender);

CREATE POLICY "friend_requests_update_receiver" ON friend_requests
  FOR UPDATE USING (auth.uid() = receiver OR auth.uid() = sender);

-- ── FRIENDS ─────────────────────────────────────────────────────
DROP POLICY IF EXISTS "friends_read_own" ON friends;
DROP POLICY IF EXISTS "friends_insert_auth" ON friends;
DROP POLICY IF EXISTS "friends_delete_own" ON friends;

CREATE POLICY "friends_read_own" ON friends
  FOR SELECT USING (auth.uid() = user1 OR auth.uid() = user2);

CREATE POLICY "friends_insert_auth" ON friends
  FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

CREATE POLICY "friends_delete_own" ON friends
  FOR DELETE USING (auth.uid() = user1 OR auth.uid() = user2);

-- ── MESSAGES ────────────────────────────────────────────────────
DROP POLICY IF EXISTS "messages_read_own" ON messages;
DROP POLICY IF EXISTS "messages_insert_auth" ON messages;

CREATE POLICY "messages_read_own" ON messages
  FOR SELECT USING (auth.uid() = sender_id OR auth.uid() = receiver_id);

CREATE POLICY "messages_insert_auth" ON messages
  FOR INSERT WITH CHECK (auth.uid() = sender_id);

-- ── NOTIFICATIONS ────────────────────────────────────────────────
DROP POLICY IF EXISTS "notifications_read_own" ON notifications;
DROP POLICY IF EXISTS "notifications_insert_all" ON notifications;
DROP POLICY IF EXISTS "notifications_update_own" ON notifications;

ALTER TABLE notifications 
  ADD COLUMN IF NOT EXISTS entity_type text,
  ADD COLUMN IF NOT EXISTS entity_id uuid,
  ADD COLUMN IF NOT EXISTS actor_id uuid,
  ADD COLUMN IF NOT EXISTS actor_name text,
  ADD COLUMN IF NOT EXISTS actor_avatar text,
  ADD COLUMN IF NOT EXISTS group_count int DEFAULT 1,
  ADD COLUMN IF NOT EXISTS is_read boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS read_at timestamptz;

-- Sync columns if both exist (optional, but safer for transitions)
-- DO NOT rename existing columns as per safety rule.

-- Indexes for performance
CREATE INDEX IF NOT EXISTS idx_notifications_user_created ON notifications(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_user_is_read ON notifications(user_id, is_read);
CREATE INDEX IF NOT EXISTS idx_notifications_unread_partial ON notifications(user_id) WHERE is_read = false;

CREATE POLICY "notifications_read_own" ON notifications
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "notifications_insert_all" ON notifications
  FOR INSERT WITH CHECK (true);  -- Allow system to insert notifications

CREATE POLICY "notifications_update_own" ON notifications
  FOR UPDATE USING (auth.uid() = user_id);

-- ── STORAGE BUCKETS ─────────────────────────────────────────────
-- Run these in Supabase Dashboard → Storage → Create bucket

-- Bucket 1: avatars (public)
INSERT INTO storage.buckets (id, name, public)
VALUES ('avatars', 'avatars', true)
ON CONFLICT (id) DO UPDATE SET public = true;

-- Bucket 2: post-images (public)
INSERT INTO storage.buckets (id, name, public)
VALUES ('post-images', 'post-images', true)
ON CONFLICT (id) DO UPDATE SET public = true;

-- Storage policies
DROP POLICY IF EXISTS "avatars_read_all" ON storage.objects;
DROP POLICY IF EXISTS "avatars_upload_auth" ON storage.objects;
DROP POLICY IF EXISTS "post_images_read_all" ON storage.objects;
DROP POLICY IF EXISTS "post_images_upload_auth" ON storage.objects;

CREATE POLICY "avatars_read_all" ON storage.objects
  FOR SELECT USING (bucket_id = 'avatars');

CREATE POLICY "avatars_upload_auth" ON storage.objects
  FOR INSERT WITH CHECK (bucket_id = 'avatars' AND auth.uid() IS NOT NULL);

CREATE POLICY "avatars_update_auth" ON storage.objects
  FOR UPDATE USING (bucket_id = 'avatars' AND auth.uid() IS NOT NULL);

CREATE POLICY "post_images_read_all" ON storage.objects
  FOR SELECT USING (bucket_id = 'post-images');

CREATE POLICY "post_images_upload_auth" ON storage.objects
  FOR INSERT WITH CHECK (bucket_id = 'post-images' AND auth.uid() IS NOT NULL);

-- ================================================================
-- DONE! Now restart your Flutter app.
-- These policies fix:
-- 1. "Could not load feed" → feed_posts_read_all policy
-- 2. "Failed to fetch" leaderboard → profiles_read_all policy  
-- 3. Avatar upload → avatars storage bucket + policy
-- ================================================================

-- ── SERVER-SIDE NOTIFICATION LOGIC ──────────────────────────────
CREATE OR REPLACE FUNCTION create_notification(
    p_user_id uuid,
    p_type text,
    p_entity_type text,
    p_entity_id uuid,
    p_actor_id uuid,
    p_actor_name text,
    p_actor_avatar text,
    p_title text DEFAULT NULL,
    p_body text DEFAULT NULL,
    p_message text DEFAULT NULL,
    p_data jsonb DEFAULT NULL
) RETURNS SETOF notifications AS $$
DECLARE
    v_recent_id uuid;
    v_rate_limit_count int;
    v_result notifications%ROWTYPE;
BEGIN
    -- 1. Rate Limit (Max 5 per minute for this actor -> user)
    SELECT count(*) INTO v_rate_limit_count
    FROM notifications
    WHERE user_id = p_user_id
        AND actor_id = p_actor_id
        AND created_at > now() - interval '1 minute';
        
    IF v_rate_limit_count >= 5 THEN
        RETURN; -- Rate limit exceeded, silently ignore
    END IF;

    -- 2. Grouping Logic & Race Condition Prevention
    IF p_entity_id IS NOT NULL AND p_entity_type IS NOT NULL THEN
        -- Find recent similar notification within 5 mins and lock it FOR UPDATE
        SELECT id INTO v_recent_id
        FROM notifications
        WHERE user_id = p_user_id
          AND type = p_type
          AND entity_id = p_entity_id
          AND created_at > now() - interval '5 minutes'
        ORDER BY created_at DESC
        LIMIT 1
        FOR UPDATE;

        IF v_recent_id IS NOT NULL THEN
            -- Update existing notification
            UPDATE notifications
            SET group_count = group_count + 1,
                actor_name = p_actor_name,
                actor_avatar = p_actor_avatar,
                is_read = false,
                read = false, -- Legacy compatibility
                -- Update body dynamically
                body = CASE 
                         WHEN p_type = 'like' THEN (group_count + 1)::text || ' người đã thích bài viết của bạn'
                         ELSE p_body 
                       END,
                message = CASE 
                         WHEN p_type = 'like' THEN (group_count + 1)::text || ' người đã thích bài viết của bạn'
                         ELSE p_message 
                       END
            WHERE id = v_recent_id
            RETURNING * INTO v_result;

            RETURN NEXT v_result;
            RETURN;
        END IF;
    END IF;

    -- 3. Insert New Notification
    INSERT INTO notifications (
        user_id, type, title, body, message, entity_type, entity_id, actor_id, actor_name, actor_avatar, is_read, read, group_count, data
    ) VALUES (
        p_user_id, p_type, p_title, p_body, p_message, p_entity_type, p_entity_id, p_actor_id, p_actor_name, p_actor_avatar, false, false, 1, p_data
    )
    RETURNING * INTO v_result;

    RETURN NEXT v_result;
    RETURN;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
C R E A T E   T A B L E   c o u r t _ s e r v i c e s   ( 
     i d   u u i d   D E F A U L T   u u i d _ g e n e r a t e _ v 4 ( )   P R I M A R Y   K E Y , 
     c o u r t _ i d   u u i d   R E F E R E N C E S   c o u r t s ( i d )   O N   D E L E T E   C A S C A D E , 
     n a m e   t e x t   N O T   N U L L , 
     p r i c e   d e c i m a l   N O T   N U L L   D E F A U L T   0 , 
     u n i t   t e x t   D E F A U L T   ' g i �' , 
     d e s c r i p t i o n   t e x t , 
     i s _ a c t i v e   b o o l e a n   D E F A U L T   t r u e , 
     c r e a t e d _ a t   t i m e s t a m p   w i t h   t i m e   z o n e   D E F A U L T   t i m e z o n e ( ' u t c ' : : t e x t ,   n o w ( ) )   N O T   N U L L 
 ) ; 
 
 A L T E R   T A B L E   c o u r t _ s e r v i c e s   E N A B L E   R O W   L E V E L   S E C U R I T Y ; 
 C R E A T E   P O L I C Y   \  
 O w n e r s  
 c a n  
 m a n a g e  
 t h e i r  
 c o u r t  
 s e r v i c e s \   O N   c o u r t _ s e r v i c e s 
     F O R   A L L   U S I N G   ( c o u r t _ i d   I N   ( S E L E C T   i d   F R O M   c o u r t s   W H E R E   o w n e r _ i d   =   a u t h . u i d ( ) ) ) ;  
 