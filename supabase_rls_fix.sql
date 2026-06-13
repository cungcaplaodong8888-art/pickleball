-- ============================================================
-- SQL FINAL — Pickleball Pro  
-- Fix lỗi: operator does not exist: text = uuid
-- Chạy TOÀN BỘ trong Supabase SQL Editor
-- ============================================================

-- ════════════════════════════════════════════════════════════
-- PHẦN 1: SCHEMA — đảm bảo cột tồn tại đúng kiểu
-- ════════════════════════════════════════════════════════════

-- feed_posts: count columns mặc định 0 (không NULL)
ALTER TABLE feed_posts
  ADD COLUMN IF NOT EXISTS like_count     INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS comment_count  INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS image_url      TEXT,
  ADD COLUMN IF NOT EXISTS feed_image_url TEXT;

-- post_comments: cột parent_id kiểu uuid cho tính năng Reply
ALTER TABLE post_comments
  ADD COLUMN IF NOT EXISTS parent_id UUID REFERENCES post_comments(id) ON DELETE CASCADE;

-- ════════════════════════════════════════════════════════════
-- PHẦN 2: RLS — feed_posts
-- ════════════════════════════════════════════════════════════

ALTER TABLE feed_posts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "feed_posts_select" ON feed_posts;
DROP POLICY IF EXISTS "feed_posts_insert" ON feed_posts;
DROP POLICY IF EXISTS "feed_posts_update" ON feed_posts;
DROP POLICY IF EXISTS "feed_posts_delete" ON feed_posts;

CREATE POLICY "feed_posts_select"
  ON feed_posts FOR SELECT TO authenticated USING (true);

CREATE POLICY "feed_posts_insert"
  ON feed_posts FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = user_id::uuid);

CREATE POLICY "feed_posts_update"
  ON feed_posts FOR UPDATE TO authenticated
  USING (true) WITH CHECK (true);

CREATE POLICY "feed_posts_delete"
  ON feed_posts FOR DELETE TO authenticated
  USING (auth.uid() = user_id::uuid);

-- ════════════════════════════════════════════════════════════
-- PHẦN 3: RLS — post_comments
-- ════════════════════════════════════════════════════════════

ALTER TABLE post_comments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "post_comments_select" ON post_comments;
DROP POLICY IF EXISTS "post_comments_insert" ON post_comments;
DROP POLICY IF EXISTS "post_comments_delete" ON post_comments;

CREATE POLICY "post_comments_select"
  ON post_comments FOR SELECT TO authenticated USING (true);

CREATE POLICY "post_comments_insert"
  ON post_comments FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = user_id::uuid);

CREATE POLICY "post_comments_delete"
  ON post_comments FOR DELETE TO authenticated
  USING (auth.uid() = user_id::uuid);

-- ════════════════════════════════════════════════════════════
-- PHẦN 4: RLS — post_likes
-- ════════════════════════════════════════════════════════════

ALTER TABLE post_likes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "post_likes_select" ON post_likes;
DROP POLICY IF EXISTS "post_likes_insert" ON post_likes;
DROP POLICY IF EXISTS "post_likes_delete" ON post_likes;

CREATE POLICY "post_likes_select"
  ON post_likes FOR SELECT TO authenticated USING (true);

CREATE POLICY "post_likes_insert"
  ON post_likes FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = user_id::uuid);

-- Chỉ xóa like của chính mình
CREATE POLICY "post_likes_delete"
  ON post_likes FOR DELETE TO authenticated
  USING (auth.uid() = user_id::uuid);

-- ════════════════════════════════════════════════════════════
-- PHẦN 5: RLS — comment_likes
-- ════════════════════════════════════════════════════════════

ALTER TABLE comment_likes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "comment_likes_select" ON comment_likes;
DROP POLICY IF EXISTS "comment_likes_insert" ON comment_likes;
DROP POLICY IF EXISTS "comment_likes_delete" ON comment_likes;

CREATE POLICY "comment_likes_select"
  ON comment_likes FOR SELECT TO authenticated USING (true);

CREATE POLICY "comment_likes_insert"
  ON comment_likes FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = user_id::uuid);

CREATE POLICY "comment_likes_delete"
  ON comment_likes FOR DELETE TO authenticated
  USING (auth.uid() = user_id::uuid);

-- ════════════════════════════════════════════════════════════
-- PHẦN 6: RLS — messages
-- ════════════════════════════════════════════════════════════

ALTER TABLE messages ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "messages_select"             ON messages;
DROP POLICY IF EXISTS "messages_insert"             ON messages;
DROP POLICY IF EXISTS "messages_delete"             ON messages;
DROP POLICY IF EXISTS "Allow select messages"       ON messages;
DROP POLICY IF EXISTS "Allow insert messages"       ON messages;
DROP POLICY IF EXISTS "Users can view own messages" ON messages;
DROP POLICY IF EXISTS "Users can send messages"     ON messages;
DROP POLICY IF EXISTS "Enable read for users"       ON messages;
DROP POLICY IF EXISTS "Enable insert for users"     ON messages;

CREATE POLICY "messages_select"
  ON messages FOR SELECT TO authenticated
  USING (
    auth.uid() = sender_id::uuid
    OR auth.uid() = receiver_id::uuid
  );

CREATE POLICY "messages_insert"
  ON messages FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = sender_id::uuid);

CREATE POLICY "messages_delete"
  ON messages FOR DELETE TO authenticated
  USING (auth.uid() = sender_id::uuid);

-- ════════════════════════════════════════════════════════════
-- PHẦN 7: STORAGE — bucket post-images
-- ════════════════════════════════════════════════════════════

DROP POLICY IF EXISTS "User can upload post images"     ON storage.objects;
DROP POLICY IF EXISTS "Anyone can view post images"     ON storage.objects;
DROP POLICY IF EXISTS "Allow public select"             ON storage.objects;
DROP POLICY IF EXISTS "User can delete own post images" ON storage.objects;

CREATE POLICY "Allow public select"
  ON storage.objects FOR SELECT TO public
  USING (bucket_id = 'post-images');

CREATE POLICY "User can upload post images"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'post-images');

CREATE POLICY "User can delete own post images"
  ON storage.objects FOR DELETE TO authenticated
  USING (
    bucket_id = 'post-images'
    AND (storage.foldername(name))[1] = 'posts'
    AND (storage.foldername(name))[2] = auth.uid()::text
  );

-- ════════════════════════════════════════════════════════════
-- PHẦN 8: TRIGGER tự động cập nhật like_count / comment_count
-- ════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION update_post_like_count()
RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    UPDATE feed_posts SET like_count = like_count + 1
    WHERE id = NEW.post_id::uuid;
  ELSIF TG_OP = 'DELETE' THEN
    UPDATE feed_posts SET like_count = GREATEST(like_count - 1, 0)
    WHERE id = OLD.post_id::uuid;
  END IF;
  RETURN NULL;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_post_like_count ON post_likes;
CREATE TRIGGER trg_post_like_count
  AFTER INSERT OR DELETE ON post_likes
  FOR EACH ROW EXECUTE FUNCTION update_post_like_count();

-- ──────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION update_post_comment_count()
RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    UPDATE feed_posts SET comment_count = comment_count + 1
    WHERE id = NEW.post_id::uuid;
  ELSIF TG_OP = 'DELETE' THEN
    UPDATE feed_posts SET comment_count = GREATEST(comment_count - 1, 0)
    WHERE id = OLD.post_id::uuid;
  END IF;
  RETURN NULL;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_post_comment_count ON post_comments;
CREATE TRIGGER trg_post_comment_count
  AFTER INSERT OR DELETE ON post_comments
  FOR EACH ROW EXECUTE FUNCTION update_post_comment_count();

-- ════════════════════════════════════════════════════════════
-- PHẦN 9: ĐỒNG BỘ COUNT CHO DỮ LIỆU CŨ
-- Dùng cast rõ ràng để tránh lỗi text = uuid
-- ════════════════════════════════════════════════════════════

UPDATE feed_posts fp
SET like_count = (
  SELECT COUNT(*) FROM post_likes pl
  WHERE pl.post_id::uuid = fp.id
);

UPDATE feed_posts fp
SET comment_count = (
  SELECT COUNT(*) FROM post_comments pc
  WHERE pc.post_id::uuid = fp.id
);

-- ════════════════════════════════════════════════════════════
-- KIỂM TRA — chạy sau khi script hoàn thành
-- ════════════════════════════════════════════════════════════
-- SELECT policyname, tablename, cmd FROM pg_policies
-- WHERE tablename IN (
--   'feed_posts','post_comments','post_likes','comment_likes','messages'
-- )
-- ORDER BY tablename, cmd;
--
-- SELECT id, like_count, comment_count FROM feed_posts LIMIT 5;

-- ════════════════════════════════════════════════════════════
-- PHẦN 10: RLS — notifications
-- Fix lỗi 42501: new row violates row-level security policy
-- ════════════════════════════════════════════════════════════

ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "notifications_select" ON notifications;
DROP POLICY IF EXISTS "notifications_insert" ON notifications;
DROP POLICY IF EXISTS "notifications_update" ON notifications;
DROP POLICY IF EXISTS "notifications_delete" ON notifications;

-- Chỉ xem thông báo của chính mình
CREATE POLICY "notifications_select"
  ON notifications FOR SELECT TO authenticated
  USING (auth.uid() = user_id::uuid);

-- Bất kỳ user đã đăng nhập đều có thể tạo thông báo (trigger like/comment)
CREATE POLICY "notifications_insert"
  ON notifications FOR INSERT TO authenticated
  WITH CHECK (true);

-- Đánh dấu đã đọc — chỉ của chính mình
CREATE POLICY "notifications_update"
  ON notifications FOR UPDATE TO authenticated
  USING (auth.uid() = user_id::uuid)
  WITH CHECK (auth.uid() = user_id::uuid);

-- Xóa thông báo của chính mình
CREATE POLICY "notifications_delete"
  ON notifications FOR DELETE TO authenticated
  USING (auth.uid() = user_id::uuid);

-- ════════════════════════════════════════════════════════════
-- PHẦN 11: RLS — profiles
-- Cho phép user đọc profile của người khác (friends, search)
-- ════════════════════════════════════════════════════════════

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "profiles_select" ON profiles;
DROP POLICY IF EXISTS "profiles_insert" ON profiles;
DROP POLICY IF EXISTS "profiles_update" ON profiles;

-- Bất kỳ user đã đăng nhập đều đọc được profile của người khác
CREATE POLICY "profiles_select"
  ON profiles FOR SELECT TO authenticated
  USING (true);

-- Chỉ tự tạo profile của mình
CREATE POLICY "profiles_insert"
  ON profiles FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = id);

-- Chỉ tự sửa profile của mình
CREATE POLICY "profiles_update"
  ON profiles FOR UPDATE TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- ════════════════════════════════════════════════════════════
-- PHẦN 12: ĐỒNG BỘ comment_count thực tế (fix cast uuid)
-- ════════════════════════════════════════════════════════════

UPDATE feed_posts fp
SET comment_count = (
  SELECT COUNT(*) FROM post_comments pc
  WHERE pc.post_id::uuid = fp.id
);

-- Kiểm tra kết quả
-- SELECT id, like_count, comment_count FROM feed_posts ORDER BY comment_count DESC LIMIT 10;

-- ════════════════════════════════════════════════════════════
-- PHẦN 13: RLS — friends & friend_requests
-- Fix tab Bạn bè trống do SELECT bị chặn
-- ════════════════════════════════════════════════════════════

ALTER TABLE friends ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "friends_select" ON friends;
DROP POLICY IF EXISTS "friends_insert" ON friends;
DROP POLICY IF EXISTS "friends_delete" ON friends;
DROP POLICY IF EXISTS "Users can see their own friendships" ON friends;

-- Xem bạn bè của chính mình (thử cả 2 schema cột)
CREATE POLICY "friends_select"
  ON friends FOR SELECT TO authenticated
  USING (
    auth.uid()::text = user1::text
    OR auth.uid()::text = user2::text
  );

CREATE POLICY "friends_insert"
  ON friends FOR INSERT TO authenticated
  WITH CHECK (
    auth.uid()::text = user1::text
    OR auth.uid()::text = user2::text
  );

CREATE POLICY "friends_delete"
  ON friends FOR DELETE TO authenticated
  USING (
    auth.uid()::text = user1::text
    OR auth.uid()::text = user2::text
  );

-- ── friend_requests ───────────────────────────────────────────

ALTER TABLE friend_requests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "friend_requests_select" ON friend_requests;
DROP POLICY IF EXISTS "friend_requests_insert" ON friend_requests;
DROP POLICY IF EXISTS "friend_requests_update" ON friend_requests;
DROP POLICY IF EXISTS "friend_requests_delete" ON friend_requests;

CREATE POLICY "friend_requests_select"
  ON friend_requests FOR SELECT TO authenticated
  USING (
    auth.uid()::text = sender::text
    OR auth.uid()::text = receiver::text
  );

CREATE POLICY "friend_requests_insert"
  ON friend_requests FOR INSERT TO authenticated
  WITH CHECK (auth.uid()::text = sender::text);

CREATE POLICY "friend_requests_update"
  ON friend_requests FOR UPDATE TO authenticated
  USING (
    auth.uid()::text = sender::text
    OR auth.uid()::text = receiver::text
  );

CREATE POLICY "friend_requests_delete"
  ON friend_requests FOR DELETE TO authenticated
  USING (auth.uid()::text = sender::text);

-- ════════════════════════════════════════════════════════════
-- PHẦN 14: Fix RLS friends — hỗ trợ cả user_id/friend_id
-- Chạy cái này nếu bảng friends dùng cột user_id + friend_id
-- ════════════════════════════════════════════════════════════

DROP POLICY IF EXISTS "friends_select" ON friends;

CREATE POLICY "friends_select"
  ON friends FOR SELECT TO authenticated
  USING (
    auth.uid() = user1
    OR auth.uid() = user2
    OR auth.uid() = user_id
    OR auth.uid() = friend_id
  );

-- ════════════════════════════════════════════════════════════
-- PHẦN 15: AUTO-CREATE PROFILE khi user đăng ký
-- Trigger này tự động tạo row trong bảng profiles
-- ngay khi có user mới trong auth.users
-- ════════════════════════════════════════════════════════════

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.profiles (
    id,
    display_name,
    avatar_url,
    role,
    elo_rating,
    wins,
    matches_played,
    is_verified,
    created_at
  )
  VALUES (
    NEW.id,
    COALESCE(
      NEW.raw_user_meta_data->>'display_name',
      NEW.raw_user_meta_data->>'full_name',
      split_part(NEW.email, '@', 1),
      'User'
    ),
    NEW.raw_user_meta_data->>'avatar_url',
    COALESCE(NEW.raw_user_meta_data->>'role', 'player'),
    1000,
    0,
    0,
    true,
    NOW()
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_user();

-- ── Backfill: tạo profile cho các user cũ chưa có row ────────

INSERT INTO public.profiles (id, display_name, elo_rating, wins, matches_played, is_verified, created_at)
SELECT
  u.id,
  COALESCE(
    u.raw_user_meta_data->>'display_name',
    u.raw_user_meta_data->>'full_name',
    split_part(u.email, '@', 1),
    'User'
  ),
  1000, 0, 0, true, NOW()
FROM auth.users u
WHERE NOT EXISTS (
  SELECT 1 FROM public.profiles p WHERE p.id = u.id
);

-- ════════════════════════════════════════════════════════════
-- PHẦN 16: Storage bucket avatars + RLS
-- ════════════════════════════════════════════════════════════

-- Tạo bucket avatars nếu chưa có (chạy trong SQL Editor)
INSERT INTO storage.buckets (id, name, public)
VALUES ('avatars', 'avatars', true)
ON CONFLICT (id) DO NOTHING;

-- RLS cho bucket avatars
DROP POLICY IF EXISTS "avatars_select" ON storage.objects;
DROP POLICY IF EXISTS "avatars_insert" ON storage.objects;
DROP POLICY IF EXISTS "avatars_update" ON storage.objects;
DROP POLICY IF EXISTS "avatars_delete" ON storage.objects;

CREATE POLICY "avatars_select"
  ON storage.objects FOR SELECT TO public
  USING (bucket_id = 'avatars');

CREATE POLICY "avatars_insert"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'avatars'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

CREATE POLICY "avatars_update"
  ON storage.objects FOR UPDATE TO authenticated
  USING (
    bucket_id = 'avatars'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

CREATE POLICY "avatars_delete"
  ON storage.objects FOR DELETE TO authenticated
  USING (
    bucket_id = 'avatars'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

-- Thêm cột fcm_token vào profiles cho Push Notification
ALTER TABLE profiles
  ADD COLUMN IF NOT EXISTS fcm_token TEXT,
  ADD COLUMN IF NOT EXISTS fcm_updated_at TIMESTAMPTZ;

-- ════════════════════════════════════════════════════════════
-- PHẦN 17: RLS — matches, match_players, match_results
-- ════════════════════════════════════════════════════════════

ALTER TABLE matches ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "matches_select" ON matches;
DROP POLICY IF EXISTS "matches_insert" ON matches;
DROP POLICY IF EXISTS "matches_update" ON matches;
DROP POLICY IF EXISTS "matches_delete" ON matches;

CREATE POLICY "matches_select"
  ON matches FOR SELECT TO authenticated USING (true);

CREATE POLICY "matches_insert"
  ON matches FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = host_id);

CREATE POLICY "matches_update"
  ON matches FOR UPDATE TO authenticated
  USING (true) WITH CHECK (true);

CREATE POLICY "matches_delete"
  ON matches FOR DELETE TO authenticated
  USING (auth.uid() = host_id);

-- match_players
ALTER TABLE match_players ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "match_players_select" ON match_players;
DROP POLICY IF EXISTS "match_players_insert" ON match_players;
DROP POLICY IF EXISTS "match_players_delete" ON match_players;

CREATE POLICY "match_players_select"
  ON match_players FOR SELECT TO authenticated USING (true);

CREATE POLICY "match_players_insert"
  ON match_players FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "match_players_delete"
  ON match_players FOR DELETE TO authenticated
  USING (auth.uid() = user_id);

-- match_results
ALTER TABLE match_results ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "match_results_select" ON match_results;
DROP POLICY IF EXISTS "match_results_insert" ON match_results;
DROP POLICY IF EXISTS "match_results_update" ON match_results;

CREATE POLICY "match_results_select"
  ON match_results FOR SELECT TO authenticated USING (true);

CREATE POLICY "match_results_insert"
  ON match_results FOR INSERT TO authenticated
  WITH CHECK (true);

CREATE POLICY "match_results_update"
  ON match_results FOR UPDATE TO authenticated
  USING (true) WITH CHECK (true);

-- ════════════════════════════════════════════════════════════
-- PHẦN 18: RLS — courts, bookings
-- ════════════════════════════════════════════════════════════

ALTER TABLE courts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "courts_select" ON courts;
DROP POLICY IF EXISTS "courts_insert" ON courts;
DROP POLICY IF EXISTS "courts_update" ON courts;
DROP POLICY IF EXISTS "courts_delete" ON courts;

CREATE POLICY "courts_select"
  ON courts FOR SELECT TO authenticated USING (true);

CREATE POLICY "courts_insert"
  ON courts FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = owner_id);

CREATE POLICY "courts_update"
  ON courts FOR UPDATE TO authenticated
  USING (auth.uid() = owner_id);

CREATE POLICY "courts_delete"
  ON courts FOR DELETE TO authenticated
  USING (auth.uid() = owner_id);

-- bookings
ALTER TABLE bookings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "bookings_select" ON bookings;
DROP POLICY IF EXISTS "bookings_insert" ON bookings;
DROP POLICY IF EXISTS "bookings_update" ON bookings;
DROP POLICY IF EXISTS "bookings_delete" ON bookings;

CREATE POLICY "bookings_select"
  ON bookings FOR SELECT TO authenticated
  USING (auth.uid() = owner_id OR auth.uid() IN (
    SELECT owner_id FROM courts WHERE id = court_id
  ));

CREATE POLICY "bookings_insert"
  ON bookings FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = owner_id);

CREATE POLICY "bookings_update"
  ON bookings FOR UPDATE TO authenticated
  USING (auth.uid() = owner_id OR auth.uid() IN (
    SELECT owner_id FROM courts WHERE id = court_id
  ));

CREATE POLICY "bookings_delete"
  ON bookings FOR DELETE TO authenticated
  USING (auth.uid() = owner_id);

-- ════════════════════════════════════════════════════════════
-- PHẦN 19: Túi đồ (player_inventory)
-- ════════════════════════════════════════════════════════════

CREATE TABLE IF NOT EXISTS player_inventory (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  item_name   TEXT NOT NULL,
  item_type   TEXT NOT NULL DEFAULT 'other',
  -- item_type: racket | shoes | bag | accessory | other
  brand       TEXT,
  model       TEXT,
  image_url   TEXT,
  notes       TEXT,
  is_primary  BOOLEAN DEFAULT false,
  created_at  TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE player_inventory ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "inventory_select" ON player_inventory;
DROP POLICY IF EXISTS "inventory_insert" ON player_inventory;
DROP POLICY IF EXISTS "inventory_update" ON player_inventory;
DROP POLICY IF EXISTS "inventory_delete" ON player_inventory;

-- Ai cũng xem được túi đồ của người khác
CREATE POLICY "inventory_select"
  ON player_inventory FOR SELECT TO authenticated USING (true);

CREATE POLICY "inventory_insert"
  ON player_inventory FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "inventory_update"
  ON player_inventory FOR UPDATE TO authenticated
  USING (auth.uid() = user_id);

CREATE POLICY "inventory_delete"
  ON player_inventory FOR DELETE TO authenticated
  USING (auth.uid() = user_id);
