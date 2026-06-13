-- Create match_invitations table
CREATE TABLE IF NOT EXISTS public.match_invitations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    match_id UUID NOT NULL REFERENCES public.matches(id) ON DELETE CASCADE,
    host_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    invitee_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'declined')),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- RLS Policies
ALTER TABLE public.match_invitations ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view their own invitations" 
ON public.match_invitations FOR SELECT 
USING (auth.uid() = host_id OR auth.uid() = invitee_id);

CREATE POLICY "Hosts can create invitations" 
ON public.match_invitations FOR INSERT 
WITH CHECK (auth.uid() = host_id);

CREATE POLICY "Invitees can update status" 
ON public.match_invitations FOR UPDATE 
USING (auth.uid() = invitee_id)
WITH CHECK (auth.uid() = invitee_id);

-- Trigger for updated_at
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ language 'plpgsql';

CREATE TRIGGER update_match_invitations_updated_at
BEFORE UPDATE ON public.match_invitations
FOR EACH ROW EXECUTE PROCEDURE update_updated_at_column();
