begin;

create table if not exists public.sessoes_sincronizadas (
  usuario_id uuid not null references auth.users(id) on delete cascade,
  id uuid not null,
  exercicio text not null check (exercicio in ('remada', 'extensora', 'salto', 'terra')),
  inicio_utc timestamptz not null,
  frequencia_hz integer not null check (frequencia_hz >= 0),
  total_amostras integer not null check (total_amostras > 0),
  pico_forca_n double precision,
  melhor_altura_m double precision,
  versao_metricas integer check (versao_metricas > 0),
  versao_arquivo integer not null check (versao_arquivo = 1),
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  tamanho_bytes integer not null check (tamanho_bytes between 1 and 6291456),
  estado text not null default 'pendente' check (estado in ('pendente', 'completa')),
  criada_em timestamptz not null default now(),
  confirmada_em timestamptz,
  primary key (usuario_id, id),
  check ((estado = 'completa') = (confirmada_em is not null)),
  check (versao_metricas is not null or (pico_forca_n is null and melhor_altura_m is null)),
  check (pico_forca_n is null or (
    exercicio in ('remada', 'extensora')
    and pico_forca_n > '-Infinity'::float8 and pico_forca_n < 'Infinity'::float8
  )),
  check (melhor_altura_m is null or (
    exercicio = 'salto' and melhor_altura_m >= 0 and melhor_altura_m < 'Infinity'::float8
  ))
);

create index if not exists sessoes_sincronizadas_completas
  on public.sessoes_sincronizadas (usuario_id, id) where estado = 'completa';

alter table public.sessoes_sincronizadas enable row level security;
revoke all on public.sessoes_sincronizadas from public, anon, authenticated;
grant select on public.sessoes_sincronizadas to authenticated;
grant insert (
  usuario_id, id, exercicio, inicio_utc, frequencia_hz, total_amostras,
  pico_forca_n, melhor_altura_m, versao_metricas, versao_arquivo, sha256, tamanho_bytes
) on public.sessoes_sincronizadas to authenticated;
grant select, update on public.sessoes_sincronizadas to service_role;

drop policy if exists samba_sessao_ler on public.sessoes_sincronizadas;
create policy samba_sessao_ler on public.sessoes_sincronizadas
  for select to authenticated using (
    usuario_id = (select auth.uid())
    and (select auth.jwt()->>'is_anonymous') is distinct from 'true'
  );

drop policy if exists samba_sessao_registrar on public.sessoes_sincronizadas;
create policy samba_sessao_registrar on public.sessoes_sincronizadas
  for insert to authenticated with check (
    usuario_id = (select auth.uid()) and estado = 'pendente'
    and (select auth.jwt()->>'is_anonymous') is distinct from 'true'
  );

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('samba-amostras', 'samba-amostras', false, 6291456, array['application/gzip'])
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- As políticas restritivas também limitam políticas permissivas de outros
-- recursos do projeto que porventura cubram todos os buckets.
create schema if not exists samba_privado;
grant usage on schema samba_privado to public;
create or replace function samba_privado.objeto_autorizado(caminho text, estado_esperado text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select (select auth.uid()) is not null
    and (select auth.jwt()->>'is_anonymous') is distinct from 'true'
    and exists (
      select 1 from public.sessoes_sincronizadas s
      where s.usuario_id = (select auth.uid()) and s.estado = estado_esperado
        and caminho = s.usuario_id::text || '/' || s.id::text || '/amostras-v1.csv.gz'
    )
$$;
grant execute on function samba_privado.objeto_autorizado(text, text) to public;

drop policy if exists samba_bucket_limitar_leitura on storage.objects;
create policy samba_bucket_limitar_leitura on storage.objects as restrictive
  for select to public using (
    bucket_id <> 'samba-amostras'
    or samba_privado.objeto_autorizado(name, 'completa')
  );

drop policy if exists samba_bucket_limitar_envio on storage.objects;
create policy samba_bucket_limitar_envio on storage.objects as restrictive
  for insert to public with check (
    bucket_id <> 'samba-amostras'
    or samba_privado.objeto_autorizado(name, 'pendente')
  );

drop policy if exists samba_bucket_ler on storage.objects;
create policy samba_bucket_ler on storage.objects
  for select to authenticated using (bucket_id = 'samba-amostras');

drop policy if exists samba_bucket_enviar on storage.objects;
create policy samba_bucket_enviar on storage.objects
  for insert to authenticated with check (bucket_id = 'samba-amostras');

drop policy if exists samba_bucket_imutavel on storage.objects;
create policy samba_bucket_imutavel on storage.objects as restrictive
  for update to public using (bucket_id <> 'samba-amostras')
  with check (bucket_id <> 'samba-amostras');

drop policy if exists samba_bucket_sem_exclusao on storage.objects;
create policy samba_bucket_sem_exclusao on storage.objects as restrictive
  for delete to public using (bucket_id <> 'samba-amostras');

commit;
