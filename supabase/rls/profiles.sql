-- SUPERSEDED, DO NOT RUN. The policies in force are in supabase/migrations
-- (last changed by 20270101000000_security_hardening.sql). Running this file
-- would bring back weaker ones.

CREATE POLICY "Users can read own profile" ON profiles FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "Users can update own profile" ON profiles FOR UPDATE USING (auth.uid() = user_id);
CREATE POLICY "Users can insert own profile" ON profiles FOR INSERT WITH CHECK (auth.uid() = user_id);
