-- ============================================================
-- Supabase SQL Setup: Court Services + RLS + Loyalty Points
-- Chạy trong Supabase Dashboard → SQL Editor
-- ============================================================

-- ── 1. Thêm cột loyalty_points vào profiles (nếu chưa có) ──
ALTER TABLE profiles
  ADD COLUMN IF NOT EXISTS loyalty_points INT DEFAULT 0;

-- ── 2. RLS cho bảng court_services ──────────────────────────
ALTER TABLE court_services ENABLE ROW LEVEL SECURITY;

-- Ai cũng đọc được (khách xem menu)
DROP POLICY IF EXISTS "court_services_read_all" ON court_services;
CREATE POLICY "court_services_read_all"
  ON court_services FOR SELECT
  USING (true);

-- Chỉ owner của sân mới sửa/thêm/xoá
DROP POLICY IF EXISTS "court_services_owner_insert" ON court_services;
CREATE POLICY "court_services_owner_insert"
  ON court_services FOR INSERT
  WITH CHECK (
    court_id IN (SELECT id FROM courts WHERE owner_id = auth.uid())
  );

DROP POLICY IF EXISTS "court_services_owner_update" ON court_services;
CREATE POLICY "court_services_owner_update"
  ON court_services FOR UPDATE
  USING (
    court_id IN (SELECT id FROM courts WHERE owner_id = auth.uid())
  );

DROP POLICY IF EXISTS "court_services_owner_delete" ON court_services;
CREATE POLICY "court_services_owner_delete"
  ON court_services FOR DELETE
  USING (
    court_id IN (SELECT id FROM courts WHERE owner_id = auth.uid())
  );

-- ── 3. Seed dịch vụ mẫu (thay YOUR_COURT_ID bằng court.id thực tế) ──
-- Bỏ comment và chạy khi đã biết court_id

/*
INSERT INTO court_services (id, court_id, name, price, unit, description, is_active) VALUES
  -- 🏓 Cho thuê thiết bị
  (gen_random_uuid(), 'YOUR_COURT_ID', 'Vợt Carbon Pro',         50000,  'giờ',   'Vợt carbon cao cấp, nhẹ và bền', true),
  (gen_random_uuid(), 'YOUR_COURT_ID', 'Giày chuyên dụng',       30000,  'lượt',  'Giày chống trượt cho sân pickleball', true),
  (gen_random_uuid(), 'YOUR_COURT_ID', 'Bóng thi đấu (hộp 6)',   25000,  'hộp',   'Bóng chuẩn thi đấu USAPA', true),
  
  -- 🥤 Giải khát
  (gen_random_uuid(), 'YOUR_COURT_ID', 'Nước suối',              10000,  'chai',  'Lavie 500ml', true),
  (gen_random_uuid(), 'YOUR_COURT_ID', 'Nước điện giải',         20000,  'chai',  'Revive / Pocari Sweat', true),
  (gen_random_uuid(), 'YOUR_COURT_ID', 'Combo nước + khăn lạnh', 35000,  'combo', 'Pocari + khăn ướt mint', true),
  (gen_random_uuid(), 'YOUR_COURT_ID', 'Trà đá',                  5000,  'ly',    'Trà đá truyền thống', true),
  
  -- 🎯 Dịch vụ gia tăng
  (gen_random_uuid(), 'YOUR_COURT_ID', 'Nhặt bóng',              40000,  'giờ',   'Nhân viên nhặt bóng chuyên nghiệp', true),
  (gen_random_uuid(), 'YOUR_COURT_ID', 'HLV cá nhân (Coach)',   150000,  'giờ',   'Huấn luyện viên kèm cặp 1-1', true),
  (gen_random_uuid(), 'YOUR_COURT_ID', 'Quay video highlight',   100000, 'trận',  'Quay + edit video trận đấu', true);
*/

-- ── 4. RPC tích điểm loyalty (gọi từ Dart) ─────────────────
CREATE OR REPLACE FUNCTION add_loyalty_points(
  p_user_id UUID,
  p_points INT
) RETURNS INT AS $$
DECLARE
  new_total INT;
BEGIN
  UPDATE profiles 
  SET loyalty_points = COALESCE(loyalty_points, 0) + p_points
  WHERE id = p_user_id
  RETURNING loyalty_points INTO new_total;
  
  RETURN COALESCE(new_total, 0);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
