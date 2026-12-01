-- Run once in the Supabase SQL editor.
create table public.messages (
  id         bigint generated always as identity primary key,
  user_id    uuid not null default auth.uid() references auth.users on delete cascade,
  name       text not null check (char_length(name) between 1 and 40),
  body       text not null check (char_length(body) between 1 and 280),
  created_at timestamptz not null default now()
);

alter table public.messages enable row level security;

-- Newer projects don't auto-grant new tables to the API roles. RLS still filters rows.
grant select on public.messages to anon, authenticated;
grant insert, delete on public.messages to authenticated;

-- Anyone (even signed out) can read.
create policy "read all" on public.messages
  for select using (true);

-- Signed-in users can only post as themselves.
create policy "insert own" on public.messages
  for insert to authenticated
  with check (user_id = auth.uid());

-- Users can only delete their own posts.
create policy "delete own" on public.messages
  for delete to authenticated
  using (user_id = auth.uid());

-- Stream inserts/deletes to clients.
alter publication supabase_realtime add table public.messages;
