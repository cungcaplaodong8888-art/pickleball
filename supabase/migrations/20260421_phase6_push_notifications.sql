-- Phase 6: Push Notifications for Owner Payment Review (Final Hardening)
-- This script sets up a database trigger to send push notifications when a payment is submitted.

-- 1. Create the Trigger Function
CREATE OR REPLACE FUNCTION public.fn_trigger_payment_push()
RETURNS TRIGGER AS $$
DECLARE
  v_fcm_token TEXT;
  v_actor_name TEXT;
  v_match_title TEXT;
  v_match_id UUID;
BEGIN
  -- FILTER: Only handle match notifications with payment_submitted action
  IF (NEW.type = 'match' AND (NEW.data->>'action' = 'payment_submitted')) THEN
    
    -- DEDUPLICATION: Avoid duplicate pushes within a 2-minute window
    IF EXISTS (
      SELECT 1 FROM public.notifications
      WHERE user_id = NEW.user_id
        AND entity_id = NEW.entity_id
        AND actor_id = NEW.actor_id
        AND type = NEW.type
        AND (data->>'action' = 'payment_submitted')
        AND created_at < NEW.created_at
        AND created_at > (NEW.created_at - INTERVAL '2 minutes')
        AND id != NEW.id
    ) THEN
      RETURN NEW;
    END IF;

    -- DATA GATHERING: Get recipient token and human-readable names
    SELECT fcm_token INTO v_fcm_token FROM public.profiles WHERE id = NEW.user_id;
    SELECT display_name INTO v_actor_name FROM public.profiles WHERE id = NEW.actor_id;
    
    -- SAFE CASTING: Use BEGIN/EXCEPTION to safely handle potentially malformed UUIDs
    BEGIN
      v_match_id := NEW.entity_id::uuid;
    EXCEPTION WHEN others THEN
      v_match_id := NULL;
    END;

    -- Only query matches if UUID cast was successful
    IF v_match_id IS NOT NULL THEN
      SELECT title INTO v_match_title FROM public.matches WHERE id = v_match_id;
    END IF;

    -- PUSH EXECUTION: Require a valid, non-empty FCM token
    IF v_fcm_token IS NOT NULL AND btrim(v_fcm_token) <> '' THEN
      -- Asynchronous Edge Function call via pg_net
      PERFORM net.http_post(
        url := 'https://[[PROJECT_REF]].supabase.co/functions/v1/send-push-notification',
        headers := jsonb_build_object(
          'Content-Type', 'application/json'
        ),
        body := jsonb_build_object(
          'fcm_token', v_fcm_token,
          'title', '💰 Thanh toán mới',
          'body', COALESCE(v_actor_name, 'Người chơi') || ' đã gửi thanh toán cho trận ' || COALESCE(v_match_title, 'của bạn') || '.',
          'data', jsonb_build_object(
            'type', 'payment_review',
            'entity_type', 'match',
            'entity_id', NEW.entity_id,
            'route', 'owner_match_detail', -- Stable route key for production deep-linking
            'click_action', 'FLUTTER_NOTIFICATION_CLICK'
          )
        )
      );
    END IF;
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 2. Attach the Trigger
DROP TRIGGER IF EXISTS tr_payment_push ON public.notifications;
CREATE TRIGGER tr_payment_push
AFTER INSERT ON public.notifications
FOR EACH ROW EXECUTE FUNCTION public.fn_trigger_payment_push();
