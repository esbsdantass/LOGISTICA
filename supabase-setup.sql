-- ============================================================
-- ROTA EXPRESS SaaS — Setup Supabase (multiempresas)
-- Rode este SQL no SQL Editor do seu projeto Supabase.
-- Base: projeto ROTA EXPRESS (github.com/esbsdantass/ROTA-EXPRESS)
--
-- Modelo de acesso:
--   super_admin → gerencia empresas, administradores, motoboys e todas as rotas
--   admin       → gerencia apenas rotas/pedidos da própria empresa
--   motoboy     → vê apenas as rotas ATRIBUÍDAS a ele e atualiza o status
--                 das entregas (atualização em tempo real)
-- ============================================================

-- ============================================================
-- 1) TABELA DE EMPRESAS
-- ============================================================
create table if not exists public.companies (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  legal_name text default '',
  document text default '',          -- CNPJ/CPF só dígitos
  phone text default '',
  email text default '',
  city text default '',
  status text not null default 'ativa', -- ativa | suspensa
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ============================================================
-- 2) PERFIS (super admin e admins vinculados a empresas)
-- ============================================================
create table if not exists public.admin_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null unique,
  name text not null default 'Administrador',
  cpf text unique,          -- só dígitos, ex: '12345678909'
  phone text unique,        -- só dígitos com DDD, ex: '82999999999'
  role text not null default 'admin',   -- super_admin | admin | motoboy
  company_id uuid references public.companies(id) on delete set null,
  created_at timestamptz not null default now()
);

-- Migração idempotente (caso a tabela já exista do projeto antigo):
alter table public.admin_profiles add column if not exists role text not null default 'admin';
alter table public.admin_profiles add column if not exists company_id uuid references public.companies(id) on delete set null;

create index if not exists idx_admin_cpf on public.admin_profiles(cpf);
create index if not exists idx_admin_phone on public.admin_profiles(phone);
create index if not exists idx_admin_company on public.admin_profiles(company_id);

-- ============================================================
-- 3) TABELA DE ROTAS (agora com empresa e entregador)
-- ============================================================
create table if not exists public.routes (
  id text primary key,
  company_id uuid references public.companies(id) on delete cascade,
  name text not null,
  client text not null,
  driver text,
  date date,
  start_time time,
  status text not null default 'ativa', -- ativa | concluida | cancelada
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Migração idempotente (tabela vinda do projeto antigo):
alter table public.routes add column if not exists company_id uuid references public.companies(id) on delete cascade;
alter table public.routes add column if not exists driver text;
alter table public.routes add column if not exists motoboy_id uuid references public.admin_profiles(id) on delete set null;
create index if not exists idx_routes_company on public.routes(company_id);
create index if not exists idx_routes_motoboy on public.routes(motoboy_id);

-- ============================================================
-- 4) TABELA DE PEDIDOS (igual ao projeto base)
-- ============================================================
create table if not exists public.orders (
  id bigint primary key,
  route_id text not null references public.routes(id) on delete cascade,
  name text not null,
  phone text,
  address text not null,
  fee numeric not null default 0,
  status text not null default 'pendente', -- pendente | em_rota | entregue | nao_localizado
  note text,
  created_at timestamptz not null default now()
);

create index if not exists idx_orders_route on public.orders(route_id);

-- ============================================================
-- 5) FUNÇÃO is_super_admin() — usada nas políticas RLS
-- ============================================================
create or replace function public.is_super_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.admin_profiles
    where id = auth.uid() and role = 'super_admin'
  );
$$;

revoke all on function public.is_super_admin() from public;
grant execute on function public.is_super_admin() to authenticated;

-- Retorna a empresa_id do usuário logado
create or replace function public.current_company_id()
returns uuid
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select company_id from public.admin_profiles where id = auth.uid();
$$;

revoke all on function public.current_company_id() from public;
grant execute on function public.current_company_id() to authenticated;

-- O usuário logado é motoboy?
create or replace function public.is_motoboy()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.admin_profiles
    where id = auth.uid() and role = 'motoboy'
  );
$$;

revoke all on function public.is_motoboy() from public;
grant execute on function public.is_motoboy() to authenticated;

-- O motoboy pertence a uma empresa ativa? (bloqueia escrita se suspensa)
create or replace function public.motoboy_company_active()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce((
    select c.status = 'ativa'
    from public.companies c
    join public.admin_profiles ap on ap.company_id = c.id
    where ap.id = auth.uid() and ap.role = 'motoboy'
  ), false);
$$;

revoke all on function public.motoboy_company_active() from public;
grant execute on function public.motoboy_company_active() to authenticated;

-- Empresa está ativa? (bloqueia escrita de empresa suspensa)
create or replace function public.company_is_active()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce((
    select c.status = 'ativa'
    from public.companies c
    join public.admin_profiles ap on ap.company_id = c.id
    where ap.id = auth.uid()
  ), false);
$$;

revoke all on function public.company_is_active() from public;
grant execute on function public.company_is_active() to authenticated;

-- ============================================================
-- 6) ATIVAR RLS E POLÍTICAS
-- ============================================================
alter table public.companies enable row level security;
alter table public.admin_profiles enable row level security;
alter table public.routes enable row level security;
alter table public.orders enable row level security;

-- ---------- companies ----------
drop policy if exists "companies_select" on public.companies;
drop policy if exists "companies_write_super" on public.companies;
drop policy if exists "companies_update_super" on public.companies;
drop policy if exists "companies_delete_super" on public.companies;

-- Super admin vê todas; admin vê apenas a própria empresa.
create policy "companies_select" on public.companies
  for select to authenticated
  using (public.is_super_admin() or id = public.current_company_id());

-- Somente o super admin cria empresas.
create policy "companies_write_super" on public.companies
  for insert to authenticated
  with check (public.is_super_admin());

-- Somente o super admin altera empresas.
create policy "companies_update_super" on public.companies
  for update to authenticated
  using (public.is_super_admin())
  with check (public.is_super_admin());

-- Somente o super admin exclui empresas.
create policy "companies_delete_super" on public.companies
  for delete to authenticated
  using (public.is_super_admin());

-- ---------- admin_profiles ----------
drop policy if exists "admin_profiles_select" on public.admin_profiles;
drop policy if exists "admin_profiles_select_own" on public.admin_profiles;
drop policy if exists "admin_profiles_select_scope" on public.admin_profiles;
drop policy if exists "admin_profiles_update_super" on public.admin_profiles;
drop policy if exists "admin_profiles_delete_super" on public.admin_profiles;

-- Cada um lê o próprio perfil; super admin lê todos;
-- admin lê os colegas da mesma empresa.
create policy "admin_profiles_select_scope" on public.admin_profiles
  for select to authenticated
  using (
    auth.uid() = id
    or public.is_super_admin()
    or company_id = public.current_company_id()
  );

-- Só o super admin altera perfis (trocar empresa, corrígir dados).
-- A proteção de colunas abaixo impede auto-promoção a super_admin.
create policy "admin_profiles_update_super" on public.admin_profiles
  for update to authenticated
  using (public.is_super_admin())
  with check (public.is_super_admin());

drop policy if exists "admin_profiles_delete_super" on public.admin_profiles;
create policy "admin_profiles_delete_super" on public.admin_profiles
  for delete to authenticated
  using (public.is_super_admin());

-- Proteção anti-escalada: usuário não-super não pode alterar
-- o próprio papel (role) nem a empresa — apenas o super admin.
create or replace function public.protect_profile_columns()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_super_admin() then
    if new.role is distinct from old.role
       or new.company_id is distinct from old.company_id then
      raise exception 'Somente o super admin pode alterar papel ou empresa do usuário.';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_protect_profile_columns on public.admin_profiles;
create trigger trg_protect_profile_columns
  before update on public.admin_profiles
  for each row execute function public.protect_profile_columns();

-- ---------- routes ----------
drop policy if exists "routes_select_public" on public.routes;
drop policy if exists "routes_select_scope" on public.routes;
drop policy if exists "routes_write_auth" on public.routes;
drop policy if exists "routes_insert_scope" on public.routes;
drop policy if exists "routes_update_scope" on public.routes;
drop policy if exists "routes_delete_scope" on public.routes;

-- Leitura pública (necessária para a página #acompanhar).
create policy "routes_select_public" on public.routes
  for select using (true);

-- Motoboy: enxerga APENAS as rotas atribuídas a ele.
drop policy if exists "routes_select_motoboy" on public.routes;
create policy "routes_select_motoboy" on public.routes
  for select to authenticated
  using (
    public.is_motoboy()
    and motoboy_id = auth.uid()
    and company_id = public.current_company_id()
  );

-- Admin cria rotas apenas para a própria empresa; super admin para qualquer uma.
-- (a condição "not is_motoboy" impede que o perfil motoboy use esta política)
create policy "routes_insert_scope" on public.routes
  for insert to authenticated
  with check (
    public.is_super_admin()
    or (
      not public.is_motoboy()
      and company_id = public.current_company_id()
      and public.company_is_active()
    )
  );

-- Admin altera apenas rotas da própria empresa (e empresa ativa).
create policy "routes_update_scope" on public.routes
  for update to authenticated
  using (
    public.is_super_admin()
    or (
      not public.is_motoboy()
      and company_id = public.current_company_id()
      and public.company_is_active()
    )
  )
  with check (
    public.is_super_admin()
    or (
      not public.is_motoboy()
      and company_id = public.current_company_id()
      and public.company_is_active()
    )
  );

-- Motoboy: pode atualizar apenas rotas atribuídas a ele e da própria empresa.
-- (na prática o app só altera o campo status)
drop policy if exists "routes_update_motoboy" on public.routes;
create policy "routes_update_motoboy" on public.routes
  for update to authenticated
  using (
    public.is_motoboy()
    and motoboy_id = auth.uid()
    and company_id = public.current_company_id()
    and public.motoboy_company_active()
  )
  with check (
    public.is_motoboy()
    and motoboy_id = auth.uid()
    and company_id = public.current_company_id()
  );

-- Admin exclui apenas rotas da própria empresa; super admin qualquer uma.
create policy "routes_delete_scope" on public.routes
  for delete to authenticated
  using (
    public.is_super_admin()
    or (
      not public.is_motoboy()
      and company_id = public.current_company_id()
      and public.company_is_active()
    )
  );

-- ---------- orders ----------
drop policy if exists "orders_select_public" on public.orders;
drop policy if exists "orders_write_auth" on public.orders;
drop policy if exists "orders_insert_scope" on public.orders;
drop policy if exists "orders_update_scope" on public.orders;
drop policy if exists "orders_delete_scope" on public.orders;

-- Leitura pública (a página #acompanhar mostra os pedidos da rota).
create policy "orders_select_public" on public.orders
  for select using (true);

-- Motoboy: atualiza status de pedidos SOMENTE de rotas atribuídas a ele.
drop policy if exists "orders_update_motoboy" on public.orders;
create policy "orders_update_motoboy" on public.orders
  for update to authenticated
  using (
    public.is_motoboy()
    and exists (
      select 1 from public.routes r
      where r.id = route_id
        and r.motoboy_id = auth.uid()
        and r.company_id = public.current_company_id()
    )
    and public.motoboy_company_active()
  )
  with check (
    public.is_motoboy()
    and exists (
      select 1 from public.routes r
      where r.id = route_id
        and r.motoboy_id = auth.uid()
        and r.company_id = public.current_company_id()
    )
  );

create policy "orders_insert_scope" on public.orders
  for insert to authenticated
  with check (exists (
    select 1 from public.routes r
    where r.id = route_id
      and (public.is_super_admin()
           or (not public.is_motoboy()
               and r.company_id = public.current_company_id()
               and public.company_is_active()))
  ));

create policy "orders_update_scope" on public.orders
  for update to authenticated
  using (exists (
    select 1 from public.routes r
    where r.id = route_id
      and (public.is_super_admin()
           or (not public.is_motoboy()
               and r.company_id = public.current_company_id()
               and public.company_is_active()))
  ))
  with check (exists (
    select 1 from public.routes r
    where r.id = route_id
      and (public.is_super_admin()
           or (not public.is_motoboy()
               and r.company_id = public.current_company_id()
               and public.company_is_active()))
  ));

create policy "orders_delete_scope" on public.orders
  for delete to authenticated
  using (exists (
    select 1 from public.routes r
    where r.id = route_id
      and (public.is_super_admin()
           or (not public.is_motoboy()
               and r.company_id = public.current_company_id()
               and public.company_is_active()))
  ));

-- ============================================================
-- 7) LOGIN POR CPF/CELULAR (devolve papel, empresa e situação)
-- Vale para super_admin, admin E motoboy — todos entram com CPF/celular + senha.
-- ============================================================
-- Não concedemos SELECT público em admin_profiles. O cliente recebe
-- somente os dados de login do identificador informado.
drop function if exists public.lookup_admin_login(text);

create or replace function public.lookup_admin_login(p_identifier text)
returns table(email text, name text, role text, company_id uuid, company_status text)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select ap.email, ap.name, ap.role, ap.company_id, c.status
  from public.admin_profiles ap
  left join public.companies c on c.id = ap.company_id
  where ap.cpf = regexp_replace(coalesce(p_identifier, ''), '[^0-9]', '', 'g')
     or ap.phone = regexp_replace(coalesce(p_identifier, ''), '[^0-9]', '', 'g')
  limit 1;
$$;

revoke all on function public.lookup_admin_login(text) from public;
grant execute on function public.lookup_admin_login(text) to anon, authenticated;

-- ============================================================
-- 8) PERMISSÕES BASE
-- ============================================================
grant select on public.companies to authenticated;
grant select on public.admin_profiles to authenticated;
grant select on public.routes, public.orders to anon, authenticated;
grant insert, update, delete on public.routes, public.orders to authenticated;
grant insert, update, delete on public.companies to authenticated;

-- ============================================================
-- 9) TEMPO REAL — acompanhamento público automático
-- ============================================================
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'routes'
  ) then
    alter publication supabase_realtime add table public.routes;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'orders'
  ) then
    alter publication supabase_realtime add table public.orders;
  end if;
end $$;

-- ============================================================
-- 10) COMO CRIAR O SUPER ADMIN:
-- 1) No painel Supabase: Authentication > Users > Add user
--    - Email: ex. admin@rotaexpress.app (pode ser fictício)
--    - Password: a senha do super admin
--    - Marque "Auto Confirm User"
-- 2) Copie o UUID do usuário criado
-- 3) Rode o INSERT abaixo (troque os valores):
-- ============================================================
-- insert into public.admin_profiles (id, email, name, cpf, phone, role, company_id)
-- values (
--   'UUID-DO-SUPER-ADMIN-AQUI',
--   'admin@rotaexpress.app',
--   'Super Administrador',
--   '12345678909',   -- CPF só dígitos
--   '82999999999',   -- Celular só dígitos com DDD
--   'super_admin',
--   null
-- );
-- ============================================================
