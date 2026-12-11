-- =============================================================
-- Farol da Aprovação — dados do aluno na conta (mesmo login do Método Camocim)
-- Rode no Supabase: SQL Editor > New query > cole tudo > Run (uma vez).
-- Pode rodar de novo sem problema. Precisa do schema.sql do Camocim já rodado.
-- =============================================================

-- ---------- Dados do Farol de cada aluno (plano, sessões, cadernos, simulados...) ----------
create table if not exists public.farol_dados (
  user_id       uuid primary key references auth.users(id) on delete cascade,
  dados         jsonb not null default '{}'::jsonb,
  atualizado_em timestamptz not null default now(),
  constraint farol_dados_tamanho check (octet_length(dados::text) < 5000000)
);

-- ---------- Resultados enviados pelo Camocim, esperando o aluno lançar no Farol ----------
create table if not exists public.farol_eventos (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null default auth.uid() references auth.users(id) on delete cascade,
  origem       text not null default 'Método Camocim',
  pacote       jsonb not null,
  criado_em    timestamptz not null default now(),
  consumido_em timestamptz,               -- vazio = ainda não lançado nem descartado
  constraint farol_eventos_tamanho check (octet_length(pacote::text) < 200000)
);
create index if not exists farol_eventos_pendentes_idx on public.farol_eventos(user_id, criado_em) where consumido_em is null;

-- O servidor grava a hora: o aparelho do aluno não escolhe a data de atualização
create or replace function public.farol_carimbar()
returns trigger language plpgsql set search_path = public as $$
begin
  new.atualizado_em := now();
  return new;
end $$;
drop trigger if exists farol_carimbar on public.farol_dados;
create trigger farol_carimbar before insert or update on public.farol_dados
  for each row execute function public.farol_carimbar();

-- =============================================================
-- Permissões e regras de acesso (Row Level Security)
-- Aluno: lê e grava só os próprios dados, e só com acesso ativo.
-- Administrador (mentor): lê os dados de todos os alunos.
-- =============================================================
grant select, insert, update, delete on public.farol_dados, public.farol_eventos to authenticated;
alter table public.farol_dados   enable row level security;
alter table public.farol_eventos enable row level security;

drop policy if exists "farol_dados: ler" on public.farol_dados;
create policy "farol_dados: ler" on public.farol_dados
  for select using (user_id = auth.uid() or public.is_admin());
drop policy if exists "farol_dados: criar" on public.farol_dados;
create policy "farol_dados: criar" on public.farol_dados
  for insert with check (user_id = auth.uid() and public.acesso_ativo());
drop policy if exists "farol_dados: alterar" on public.farol_dados;
create policy "farol_dados: alterar" on public.farol_dados
  for update using (user_id = auth.uid() and public.acesso_ativo()) with check (user_id = auth.uid());
drop policy if exists "farol_dados: excluir" on public.farol_dados;
create policy "farol_dados: excluir" on public.farol_dados
  for delete using (user_id = auth.uid() or public.is_admin());

drop policy if exists "farol_eventos: ler" on public.farol_eventos;
create policy "farol_eventos: ler" on public.farol_eventos
  for select using (user_id = auth.uid() or public.is_admin());
drop policy if exists "farol_eventos: criar" on public.farol_eventos;
create policy "farol_eventos: criar" on public.farol_eventos
  for insert with check (user_id = auth.uid() and public.acesso_ativo());
drop policy if exists "farol_eventos: marcar" on public.farol_eventos;
create policy "farol_eventos: marcar" on public.farol_eventos
  for update using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "farol_eventos: excluir" on public.farol_eventos;
create policy "farol_eventos: excluir" on public.farol_eventos
  for delete using (user_id = auth.uid() or public.is_admin());
