-- ─────────────────────────────────────────────────────────────────────────────
-- Migration: Court Clusters (Cụm sân)
-- Date: 2026-04-19
-- Description:
--   Adds a court_clusters table and a cluster_id FK on courts.
--   Existing courts are unaffected (cluster_id is nullable).
-- ─────────────────────────────────────────────────────────────────────────────

-- 1. Create court_clusters table
CREATE TABLE IF NOT EXISTS court_clusters (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name        TEXT NOT NULL,
  owner_id    UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  description TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. Add cluster_id to courts (nullable — backward compatible)
ALTER TABLE courts
  ADD COLUMN IF NOT EXISTS cluster_id UUID REFERENCES court_clusters(id) ON DELETE SET NULL;

-- 3. Index for fast owner lookups
CREATE INDEX IF NOT EXISTS idx_court_clusters_owner ON court_clusters(owner_id);
CREATE INDEX IF NOT EXISTS idx_courts_cluster ON courts(cluster_id);

-- 4. RLS: owners can only see/manage their own clusters
ALTER TABLE court_clusters ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Owner can manage own clusters"
  ON court_clusters
  FOR ALL
  USING (owner_id = auth.uid())
  WITH CHECK (owner_id = auth.uid());

CREATE POLICY "Public can read clusters"
  ON court_clusters
  FOR SELECT
  USING (true);
