-- LA TECH: aviso no Telegram a cada venda.
-- 1) Troque COLE_O_TOKEN e COLE_O_CHAT_ID lá embaixo. 2) Cole tudo no SQL Editor do Supabase e clique em Run.
-- O token fica guardado só dentro do banco, numa área que o app e a internet não conseguem ler.

create extension if not exists pg_net;
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists private.notif (id int primary key default 1, token text not null, chat_id text not null);

create or replace function private.brl(v numeric) returns text language sql immutable as $$
  select 'R$ ' || replace(replace(replace(to_char(coalesce(v,0), 'FM999,999,990.00'), ',', '#'), '.', ','), '#', '.')
$$;

create or replace function public.latech_notifica() returns trigger
language plpgsql security definer set search_path = public, private as $$
declare
  cfg private.notif%rowtype;
  msg text;
  q numeric; u numeric; c numeric;
  total numeric;
begin
  select * into cfg from private.notif where id = 1;
  if cfg.token is null then return new; end if;

  -- Venda de produto
  if new.col = 'movs' and new.data->>'tipo' = 'venda' and tg_op = 'INSERT' then
    q := coalesce((new.data->>'qtd')::numeric, 0);
    u := coalesce((new.data->>'unit')::numeric, 0);
    c := coalesce((new.data->>'custo')::numeric, 0);
    msg := '🛒 Nova venda' || chr(10) ||
           q::int || 'x ' || coalesce(new.data->>'nome', '') || chr(10) ||
           'Total: ' || private.brl(q*u) || chr(10) ||
           'Lucro: ' || private.brl(q*(u-c)) ||
           case when coalesce(new.data->>'obs','') <> '' then chr(10) || 'Obs.: ' || (new.data->>'obs') else '' end;

  -- Ordem de serviço entregue (conta como venda de serviço)
  elsif new.col = 'os' and new.data->>'status' = 'Entregue'
        and (tg_op = 'INSERT' or coalesce(old.data->>'status','') <> 'Entregue') then
    select coalesce(sum((p->>'venda')::numeric * (p->>'qtd')::numeric), 0)
      into total from jsonb_array_elements(coalesce(new.data->'pecas', '[]'::jsonb)) p;
    total := total + coalesce((new.data->>'mao')::numeric, 0) - coalesce((new.data->>'desc')::numeric, 0);
    msg := '🔧 OS #' || coalesce(new.data->>'num','') || ' entregue' || chr(10) ||
           coalesce(new.data->>'cliente','') || ' · ' || coalesce(new.data->>'aparelho','') || chr(10) ||
           'Total: ' || private.brl(total);
  else
    return new;
  end if;

  perform net.http_post(
    url := 'https://api.telegram.org/bot' || cfg.token || '/sendMessage',
    body := jsonb_build_object('chat_id', cfg.chat_id, 'text', msg),
    headers := '{"Content-Type":"application/json"}'::jsonb
  );
  return new;
exception when others then
  return new; -- um erro no aviso nunca impede de salvar a venda
end $$;

revoke all on function public.latech_notifica() from public, anon, authenticated;

drop trigger if exists latech_notifica on public.docs;
create trigger latech_notifica after insert or update on public.docs
  for each row execute function public.latech_notifica();

-- Seus dados do Telegram (troque os dois valores):
insert into private.notif (id, token, chat_id) values (1, 'COLE_O_TOKEN', 'COLE_O_CHAT_ID')
  on conflict (id) do update set token = excluded.token, chat_id = excluded.chat_id;
