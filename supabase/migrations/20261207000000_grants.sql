-- Explicit grants. Newer Supabase projects no longer hand table and function
-- privileges to the API roles by default, so the first setup run failed with
-- "permission denied for function ingest_event". Grants are idempotent.

grant usage on schema public to authenticated, service_role;

-- Edge functions (ingest, mcp) run as service_role.
grant execute on function public.ingest_event(jsonb)     to service_role;
grant execute on function public.take_answer(bigint)     to service_role;
grant execute on function public.mark_stale(interval)    to service_role;
grant execute on function public.status_for_event(text)  to service_role;
grant all on all tables    in schema public to service_role;
grant all on all sequences in schema public to service_role;

-- The signed-in owner (apps). Row level security policies still apply.
grant select         on public.sessions, public.events, public.scheduled_runs to authenticated;
grant select, update on public.alerts   to authenticated;
grant select, insert on public.commands to authenticated;
grant select, insert, update, delete on public.devices to authenticated;
grant usage on all sequences in schema public to authenticated;
