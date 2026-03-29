# TODO - Court Services System

## Phase 1: Supabase Table
- [ ] Run SQL:

```
CREATE TABLE court_services (
  id uuid DEFAULT uuid_generate_v4() PRIMARY KEY,
  court_id uuid REFERENCES courts(id) ON DELETE CASCADE,
  name text NOT NULL,
  price decimal NOT NULL DEFAULT 0,
  unit text DEFAULT 'giờ',
  description text,
  is_active boolean DEFAULT true,
  created_at timestamp with time zone DEFAULT timezone('utc'::text, now()) NOT NULL
);
ALTER TABLE court_services ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Owners can manage" ON court_services FOR ALL USING (court_id IN (SELECT id FROM courts WHERE owner_id = auth.uid()));
```

## Phase 2: edit_court_screen.dart
- [ ] Add ExpansionTile 'Quản lý Dịch vụ' (Retro style: vàng nhạt #DAA520, xanh rêu #8B9A46)
- [ ] ListView services (load .select().eq('court_id', court.id).order('created_at'))
- [ ] FAB add dialog (name, price, unit, desc)
- [ ] Swipe to delete/edit, toggle is_active.

## Phase 3: court_detail_screen.dart
- [ ] Section 'Dịch vụ' CheckboxListTile for is_active=true
- [ ] selectedServices list, total_price = hourly * hours + sum prices
- [ ] Update _showCreateMatch or booking button with services.

## Phase 4: Booking
- [ ] lib/logic/booking_provider.dart insert bookings.services_selected = jsonEncode(selected)

Ready for edits.

