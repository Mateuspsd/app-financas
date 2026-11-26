-- Prumo · histórico automático de versões
-- Cole no Supabase em SQL Editor e clique em Run. Pode rodar mais de uma vez.
create table if not exists public.estado_historico (
  id bigserial primary key,
  user_id uuid not null references auth.users on delete cascade,
  dados jsonb not null,
  n_lanc int,
  salvo timestamptz not null default now()
);
create index if not exists estado_historico_user on public.estado_historico (user_id, salvo desc);
alter table public.estado_historico enable row level security;
drop policy if exists "ver meu historico" on public.estado_historico;
create policy "ver meu historico" on public.estado_historico for select using (auth.uid() = user_id);

-- toda vez que os dados mudam, guarda a versão anterior (no máximo uma a cada 10 minutos, e sempre antes de uma grande perda)
create or replace function public.guardar_versao() returns trigger
language plpgsql security definer set search_path = public as $$
declare n_old int; n_new int; ultima timestamptz;
begin
  n_old := coalesce(jsonb_array_length(old.dados->'lanc'),0) + coalesce(jsonb_array_length(old.dados->'contas'),0);
  n_new := coalesce(jsonb_array_length(new.dados->'lanc'),0) + coalesce(jsonb_array_length(new.dados->'contas'),0);
  select max(salvo) into ultima from estado_historico where user_id = old.user_id;
  if n_old > 0 and (ultima is null or ultima < now() - interval '10 minutes' or n_new < n_old * 0.8) then
    insert into estado_historico (user_id, dados, n_lanc) values (old.user_id, old.dados, n_old);
    delete from estado_historico where user_id = old.user_id and id not in
      (select id from estado_historico where user_id = old.user_id order by salvo desc limit 60);
  end if;
  return new;
end $$;
drop trigger if exists guardar_versao on public.estado;
create trigger guardar_versao before update on public.estado for each row execute function public.guardar_versao();
