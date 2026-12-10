-- LA TECH: cole tudo isto no Supabase > SQL Editor e clique em "Run".
create table if not exists public.docs (
  col text not null,
  id text not null,
  data jsonb not null,
  updated_at timestamptz not null default now(),
  primary key (col, id)
);
alter table public.docs enable row level security;
-- Dá acesso à tabela para quem fez login (projetos novos do Supabase não fazem isso sozinhos).
grant usage on schema public to authenticated;
grant select, insert, update, delete on table public.docs to authenticated;
-- Só quem fez login (você e o sócio) lê e grava.
drop policy if exists "logados leem" on public.docs;
drop policy if exists "logados gravam" on public.docs;
create policy "logados leem" on public.docs for select to authenticated using (true);
create policy "logados gravam" on public.docs for all to authenticated using (true) with check (true);
-- Atualização ao vivo entre os celulares.
alter table public.docs replica identity full;
do $$ begin
  alter publication supabase_realtime add table public.docs;
exception when duplicate_object then null; end $$;
