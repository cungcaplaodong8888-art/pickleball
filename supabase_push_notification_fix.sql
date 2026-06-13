-- ============================================================
-- FIX PUSH NOTIFICATION — match_players trigger
-- Chạy TỪNG PHẦN trong Supabase SQL Editor
-- ============================================================

-- ════════════════════════════════════════════════════════════
-- BƯỚC 1: Dọn dẹp bảng match_players
-- ════════════════════════════════════════════════════════════

DELETE FROM public.match_players;

-- Kiểm tra đã xóa hết chưa
-- SELECT COUNT(*) FROM public.match_players;

-- ════════════════════════════════════════════════════════════
-- BƯỚC 2: Tạo Function + Trigger gửi Push Notification
-- ════════════════════════════════════════════════════════════

-- 2a. Tạo function gọi Edge Function send-push-notification
-- ⚠️ Thay 2 giá trị này bằng thông tin project của bạn:
--    Project URL: Supabase Dashboard → Settings → API → Project URL
--    Service Role Key: Supabase Dashboard → Settings → API → service_role (secret)
CREATE OR REPLACE FUNCTION public.handle_new_match_participant()
RETURNS TRIGGER AS $$
DECLARE
  v_supabase_url  TEXT := 'https://YOUR_PROJECT_ID.supabase.co';
  v_service_key   TEXT := 'YOUR_SERVICE_ROLE_KEY';
  v_match         RECORD;
  v_new_player    RECORD;
  v_host_token    TEXT;
  v_payload       JSONB;
BEGIN
  -- Lấy thông tin trận đấu
  SELECT * INTO v_match
  FROM public.matches
  WHERE id = NEW.match_id;

  -- Lấy thông tin người vừa tham gia
  SELECT display_name INTO v_new_player
  FROM public.profiles
  WHERE id = NEW.user_id;

  -- Lấy FCM token của host
  SELECT fcm_token INTO v_host_token
  FROM public.profiles
  WHERE id = v_match.host_id
    AND fcm_token IS NOT NULL;

  -- Chỉ gửi nếu host có FCM token và người join không phải host
  IF v_host_token IS NOT NULL AND NEW.user_id != v_match.host_id THEN
    v_payload := jsonb_build_object(
      'fcm_token', v_host_token,
      'title',     'Có người tham gia trận đấu!',
      'body',      COALESCE(v_new_player.display_name, 'Một người chơi') || ' vừa tham gia trận của bạn.',
      'data',      jsonb_build_object(
                     'type',     'match_joined',
                     'match_id', NEW.match_id::text,
                     'user_id',  NEW.user_id::text
                   )
    );

    -- Gọi Edge Function qua pg_net (Supabase built-in)
    PERFORM net.http_post(
      url     := v_supabase_url || '/functions/v1/send-push-notification',
      headers := jsonb_build_object(
                   'Content-Type',  'application/json',
                   'Authorization', 'Bearer ' || v_service_key
                 ),
      body    := v_payload
    );
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 2b. Xóa trigger cũ nếu có, rồi tạo lại
DROP TRIGGER IF EXISTS on_match_participant_added ON public.match_players;

CREATE TRIGGER on_match_participant_added
  AFTER INSERT ON public.match_players
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_match_participant();

-- Kiểm tra trigger đã tồn tại
-- SELECT trigger_name, event_manipulation, event_object_table, action_timing
-- FROM information_schema.triggers
-- WHERE event_object_table = 'match_players';

-- ════════════════════════════════════════════════════════════
-- BƯỚC 3: INSERT dữ liệu mẫu để test trigger
-- Thay các UUID bên dưới bằng ID thực từ DB của bạn
-- ════════════════════════════════════════════════════════════

-- Lấy ID hợp lệ để dùng:
-- SELECT id FROM public.matches LIMIT 5;
-- SELECT id FROM public.profiles LIMIT 5;

-- Sau khi có ID thực, chạy lệnh INSERT này:
INSERT INTO public.match_players (match_id, user_id, joined_at)
SELECT
  m.id   AS match_id,
  p.id   AS user_id,
  NOW()  AS joined_at
FROM public.matches m
CROSS JOIN public.profiles p
WHERE p.id != m.host_id   -- người join không phải host
LIMIT 1;

-- Kiểm tra kết quả insert
-- SELECT * FROM public.match_players ORDER BY joined_at DESC LIMIT 5;
