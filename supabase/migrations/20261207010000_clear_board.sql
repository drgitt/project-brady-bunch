-- Let the signed-in owner remove cards from the board (one, or all).
-- Deleting a session also deletes its events, alerts and commands
-- (on delete cascade).
create policy "owner removes sessions" on public.sessions for delete to authenticated using (true);
grant delete on public.sessions to authenticated;

-- Removes the cards left by setup checks (`agentos test` and the
-- "Set up Supabase" smoke test). Real agents never use the "relay" agent.
delete from public.sessions where agent = 'relay';
