-- Agent OS: live state for every agent session.
--
-- Data flow: agent hook -> relay (normalises to an event envelope) ->
-- `ingest` edge function (checks the ingest token) -> ingest_event() here,
-- which updates the session row and opens or closes alerts. Clients follow
-- sessions, alerts and events over Supabase Realtime.

create table public.sessions (
  id            text primary key,          -- "<agent>:<host>:<vendor session id>"
  agent         text not null,             -- claude-code, codex, cursor, ...
  host          text not null default '',
  project       text not null default '',
  task          text not null default '',
  status        text not null default 'idle'
                check (status in ('running','waiting','error','done','idle','paused','stale','ended')),
  progress      int check (progress between 0 and 100),
  tokens        bigint not null default 0,
  cost_usd      numeric(12,4),             -- null = agent does not report cost
  steps         jsonb not null default '[]',
  recent_lines  jsonb not null default '[]',  -- newest first, max 20
  token_rate    jsonb not null default '[]',  -- tokens/min, last 28 minutes, oldest first
  started_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index sessions_updated_idx on public.sessions (updated_at desc);

create table public.events (
  id          bigint generated always as identity primary key,
  event_id    text not null unique,         -- set by the relay; makes ingest idempotent
  session_id  text not null references public.sessions(id) on delete cascade,
  type        text not null,
  ts          timestamptz not null default now(),
  summary     text,                         -- one line for the live feed, null = hidden
  payload     jsonb not null default '{}'
);
create index events_ts_idx on public.events (ts desc);
create index events_session_idx on public.events (session_id, ts desc);

create table public.alerts (
  id           bigint generated always as identity primary key,
  session_id   text not null references public.sessions(id) on delete cascade,
  kind         text not null check (kind in ('approval','question','error','finished')),
  text         text not null,
  questions    jsonb not null default '[]',  -- [{prompt, header?, options[], allow_text}]
  can_reply    boolean not null default false, -- true when the agent is waiting for an answer from the app
  created_at   timestamptz not null default now(),
  resolved_at  timestamptz,
  resolution   text
);
-- At most one open alert of each kind per session.
create unique index alerts_open_uniq on public.alerts (session_id, kind) where resolved_at is null;

-- Pause/resume and approval answers from the app. Adapters that can act on
-- them poll this table; others ignore it.
create table public.commands (
  id          bigint generated always as identity primary key,
  session_id  text not null references public.sessions(id) on delete cascade,
  alert_id    bigint references public.alerts(id) on delete cascade,
  command     text not null,                -- answer, pause, resume
  payload     jsonb not null default '{}',  -- answer: {"answers": [...]}
  created_at  timestamptz not null default now(),
  picked_at   timestamptz
);

create table public.scheduled_runs (
  id           bigint generated always as identity primary key,
  agent        text not null,
  task         text not null,
  next_run_at  timestamptz not null
);

-- Push tokens registered by the iPad and the Pixel.
create table public.devices (
  token            text primary key,
  platform         text not null check (platform in ('ios','android','windows','web')),
  notify_finished  boolean not null default false,
  created_at       timestamptz not null default now()
);

-- Status an event type leads to. Null = leave status as it is.
create or replace function public.status_for_event(t text) returns text
language sql immutable as $$
  select case t
    when 'session.started'  then 'idle'
    when 'turn.started'     then 'running'
    when 'tool.started'     then 'running'
    when 'tool.finished'    then 'running'
    when 'attention.needed' then 'waiting'
    when 'turn.finished'    then 'done'
    when 'turn.failed'      then 'error'
    when 'session.ended'    then 'ended'
    else null
  end
$$;

-- Applies one event envelope. Returns the alert it opened (kind, id), if any,
-- so the edge function can send a push.
--
-- Envelope fields: event_id, type, agent, host, session_id, ts, and optional
-- project, task, summary, message, progress, steps, tokens (delta),
-- cost_usd (delta), payload.
create or replace function public.ingest_event(e jsonb)
returns table (alert_id bigint, alert_kind text, alert_text text, session_status text)
language plpgsql security definer set search_path = public as $$
declare
  sid       text := coalesce(e->>'agent','unknown') || ':' || coalesce(e->>'host','') || ':' || coalesce(e->>'session_id','default');
  etype     text := e->>'type';
  ets       timestamptz := coalesce((e->>'ts')::timestamptz, now());
  new_stat  text := public.status_for_event(etype);
  line      text := nullif(e->>'summary','');
  akind     text;
  atext     text;
  aid       bigint;
  cur       public.sessions;
begin
  if etype is null or e->>'event_id' is null then
    raise exception 'event_id and type are required';
  end if;

  insert into public.sessions (id, agent, host, project, task, started_at, updated_at)
  values (sid, e->>'agent', coalesce(e->>'host',''), coalesce(e->>'project',''), coalesce(e->>'task',''), ets, ets)
  on conflict (id) do nothing;

  -- Idempotent: a repeated event_id changes nothing.
  begin
    insert into public.events (event_id, session_id, type, ts, summary, payload)
    values (e->>'event_id', sid, etype, ets, line, coalesce(e->'payload','{}'));
  exception when unique_violation then
    return query select null::bigint, null::text, null::text, (select status from public.sessions where id = sid);
    return;
  end;

  select * into cur from public.sessions where id = sid for update;

  update public.sessions s set
    status       = case
                     -- A paused session stays paused until it does real work again.
                     when new_stat is null then case when s.status = 'stale' then 'running' else s.status end
                     when s.status = 'paused' and new_stat = 'idle' then 'paused'
                     else new_stat
                   end,
    project      = coalesce(nullif(e->>'project',''), s.project),
    task         = coalesce(nullif(e->>'task',''), s.task),
    progress     = coalesce((e->>'progress')::int, s.progress),
    steps        = coalesce(e->'steps', s.steps),
    tokens       = s.tokens + coalesce((e->>'tokens')::bigint, 0),
    cost_usd     = case when e ? 'cost_usd' then coalesce(s.cost_usd, 0) + (e->>'cost_usd')::numeric else s.cost_usd end,
    recent_lines = case when line is null then s.recent_lines
                        else (select coalesce(jsonb_agg(x), '[]') from (
                                select x from jsonb_array_elements(jsonb_build_array(line) || s.recent_lines) x limit 20) q)
                   end,
    started_at   = case when etype = 'turn.started' and s.status in ('done','idle','ended') then ets else s.started_at end,
    updated_at   = greatest(s.updated_at, ets)
  where s.id = sid;

  -- Alerts: open on attention/failure/finish, close when work resumes.
  akind := case etype
             when 'attention.needed' then case when e->>'alert_kind' = 'question' then 'question' else 'approval' end
             when 'turn.failed'      then 'error'
             when 'turn.finished'    then 'finished'
           end;
  if akind is not null then
    atext := case akind
               when 'finished' then 'Finished: ' || coalesce(nullif(e->>'task',''), nullif(cur.task,''), 'task')
               when 'approval' then coalesce(nullif(e->>'message',''), line, 'Waiting for your input')
               when 'question' then coalesce(nullif(e->>'message',''), line, 'Waiting for your input')
               else coalesce(nullif(e->>'message',''), line, 'Stopped with an error')
             end;
    insert into public.alerts (session_id, kind, text, questions, can_reply, created_at)
    values (sid, akind, atext, coalesce(e->'questions','[]'), coalesce((e->>'can_reply')::boolean, false), ets)
    on conflict (session_id, kind) where resolved_at is null
      do update set text = excluded.text, questions = excluded.questions, can_reply = excluded.can_reply, created_at = excluded.created_at
    returning id into aid;
  end if;
  if etype in ('turn.started','tool.started','tool.finished','session.ended') then
    update public.alerts set resolved_at = ets, resolution = 'auto'
    where session_id = sid and resolved_at is null
      and (etype = 'session.ended' or kind in ('approval','question','error','finished'));
  end if;

  return query select aid, akind, atext, (select status from public.sessions where id = sid);
end $$;

-- Called by the relay while an agent's hook waits: returns the answers once
-- the owner has sent them from the app, and marks the command picked up.
create or replace function public.take_answer(p_alert_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  c public.commands;
begin
  select * into c from public.commands
  where alert_id = p_alert_id and command = 'answer'
  order by id desc limit 1 for update skip locked;
  if not found then
    return null;
  end if;
  update public.commands set picked_at = coalesce(picked_at, now()) where id = c.id;
  return c.payload;
end $$;

-- Marks running sessions that went quiet. Hooks fail open, so a crashed
-- agent simply stops sending; this is how the board notices.
create or replace function public.mark_stale(quiet interval default interval '10 minutes')
returns int language sql security definer set search_path = public as $$
  with s as (
    update public.sessions set status = 'stale'
    where status = 'running' and updated_at < now() - quiet
    returning 1
  ) select count(*)::int from s
$$;

-- Row level security: the dashboard has one owner. Disable public sign-ups
-- in Supabase Auth and create that one user; any signed-in user can read.
alter table public.sessions        enable row level security;
alter table public.events          enable row level security;
alter table public.alerts          enable row level security;
alter table public.commands        enable row level security;
alter table public.scheduled_runs  enable row level security;
alter table public.devices         enable row level security;

create policy "owner reads sessions" on public.sessions for select to authenticated using (true);
create policy "owner reads events"   on public.events   for select to authenticated using (true);
create policy "owner reads alerts"   on public.alerts   for select to authenticated using (true);
create policy "owner resolves alerts" on public.alerts  for update to authenticated using (true) with check (true);
create policy "owner sends commands" on public.commands for insert to authenticated with check (true);
create policy "owner reads commands" on public.commands for select to authenticated using (true);
create policy "owner reads runs"     on public.scheduled_runs for select to authenticated using (true);
create policy "owner manages devices" on public.devices for all to authenticated using (true) with check (true);

revoke execute on function public.ingest_event(jsonb) from public, anon, authenticated;
revoke execute on function public.mark_stale(interval) from public, anon, authenticated;
revoke execute on function public.take_answer(bigint) from public, anon, authenticated;

-- Realtime: stream these tables to the apps.
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.sessions, public.events, public.alerts, public.scheduled_runs;
  end if;
end $$;
