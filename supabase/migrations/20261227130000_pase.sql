-- ============================================================
-- PASE DE BATALLA: 20 niveles por temporada
--
-- La experiencia se calcula de lo que ya se guarda, sin tocar las partidas:
--   - Partida terminada (online o Historia): 10, hasta 5 por día.
--   - Misión diaria cumplida: 30.
--   - Desafío semanal cumplido: 100.
-- Cada 50 de experiencia se sube un nivel.
--
-- El camino premium está cargado para mostrarlo, pero no hay forma de
-- comprarlo ni de reclamarlo: claim_pass_reward sólo mira el gratis.
-- ============================================================

begin;

insert into public.frames (slug, name, description, price, sort_order, exclusive) values
  ('pase', 'Marco del pase', 'Sólo para quien completó los 20 niveles del pase.', 1, 22, true)
on conflict (slug) do nothing;
insert into public.medals (slug, name, description, emoji, kind, sort_order) values
  ('pase', 'A mitad de camino', 'Llegaste al nivel 10 del pase de batalla.', '🎟️', 'event', 14)
on conflict (slug) do nothing;

-- El mismo catálogo sirve para todos los meses. Quien ya tiene la medalla o el
-- marco recibe `coins` en su lugar.
create table if not exists public.pass_rewards (
  track text not null check (track in ('free', 'premium')),
  level integer not null check (level between 1 and 20),
  kind  text not null check (kind in ('coins', 'medal', 'frame', 'accessory', 'salon', 'phrases')),
  slug  text,
  label text not null,
  coins integer not null default 0 check (coins >= 0),
  primary key (track, level)
);
insert into public.pass_rewards (track, level, kind, slug, label, coins)
select 'free', n, 'coins', null, 'Monedas', case n when 1 then 50 when 5 then 100 when 15 then 150 else 25 end
  from generate_series(1, 19) n where n <> 10
on conflict (track, level) do nothing;
insert into public.pass_rewards (track, level, kind, slug, label, coins) values
  ('free', 10, 'medal', 'pase', 'Medalla', 100),
  ('free', 20, 'frame', 'pase', 'Marco del pase', 200),
  ('premium', 1, 'frame', null, 'Marco premium', 0),
  ('premium', 5, 'accessory', null, 'Accesorio exclusivo', 0),
  ('premium', 10, 'salon', null, 'Mesa exclusiva', 0),
  ('premium', 15, 'phrases', null, 'Frases exclusivas', 0),
  ('premium', 20, 'salon', null, 'Segunda mesa exclusiva', 0)
on conflict (track, level) do nothing;

create table if not exists public.pass_claims (
  season_month date not null,
  profile_id   uuid not null references public.profiles(id) on delete cascade,
  level        integer not null check (level between 1 and 20),
  claimed_at   timestamptz not null default now(),
  primary key (season_month, profile_id, level)
);
create index if not exists pass_claims_profile_idx on public.pass_claims(profile_id);

alter table public.pass_rewards enable row level security;
alter table public.pass_claims enable row level security;
revoke all on table public.pass_rewards, public.pass_claims from public, anon, authenticated;
grant all on table public.pass_rewards, public.pass_claims to service_role;

create or replace function public._pass_xp(p_uid uuid, p_month date)
returns integer language sql stable security definer set search_path = '' as $function$
  select (coalesce((select sum(least(d.partidas, 5)) * 10 from (
            select count(*) as partidas from public.objective_game_events e
             where e.profile_id = p_uid
               and e.processed_at >= p_month::timestamp at time zone 'America/Argentina/Buenos_Aires'
               and e.processed_at < (p_month + interval '1 month') at time zone 'America/Argentina/Buenos_Aires'
             group by (e.processed_at at time zone 'America/Argentina/Buenos_Aires')::date) d), 0)
        + 30 * (select count(*) from public.daily_mission_assignments a
                 where a.profile_id = p_uid and a.completed_at is not null
                   and a.local_date >= p_month and a.local_date < p_month + interval '1 month')
        + 100 * (select count(*) from public.weekly_challenge_progress w
                  where w.profile_id = p_uid
                    and w.completed_at >= p_month::timestamp at time zone 'America/Argentina/Buenos_Aires'
                    and w.completed_at < (p_month + interval '1 month') at time zone 'America/Argentina/Buenos_Aires')
         )::integer;
$function$;

-- Entrega un nivel gratis una sola vez. Devuelve false si ya estaba entregado.
create or replace function public._grant_pass_level(p_uid uuid, p_month date, p_level integer)
returns boolean language plpgsql security definer set search_path = '' as $function$
declare
  r public.pass_rewards;
  v_new boolean := false;
begin
  insert into public.pass_claims (season_month, profile_id, level) values (p_month, p_uid, p_level)
  on conflict do nothing;
  if not found then return false; end if;
  select * into strict r from public.pass_rewards where track = 'free' and level = p_level;

  if r.kind = 'medal' then
    insert into public.profile_medals (profile_id, medal_slug) values (p_uid, r.slug) on conflict do nothing;
    v_new := found;
  elsif r.kind = 'frame' then
    insert into public.profile_frames (profile_id, frame_slug) values (p_uid, r.slug) on conflict do nothing;
    v_new := found;
  end if;
  if not v_new and r.coins > 0 then
    update public.profiles set coins = coins + r.coins where id = p_uid;
  end if;
  return true;
end;
$function$;

create or replace function public._pass_view(p_uid uuid, p_month date)
returns jsonb language sql stable security definer set search_path = '' as $function$
  select jsonb_build_object(
    'number', public._season_number(p_month),
    'ends_at', (p_month + interval '1 month') at time zone 'America/Argentina/Buenos_Aires',
    'xp', x.xp, 'level', least(x.xp / 50, 20), 'xp_per_level', 50,
    'coins', (select p.coins from public.profiles p where p.id = p_uid),
    'claimed', coalesce((select jsonb_agg(c.level order by c.level) from public.pass_claims c
                          where c.season_month = p_month and c.profile_id = p_uid), '[]'::jsonb),
    'rewards', (select jsonb_agg(jsonb_build_object('track', r.track, 'level', r.level, 'kind', r.kind,
                                                    'slug', r.slug, 'label', r.label, 'coins', r.coins)
                                 order by r.level, r.track) from public.pass_rewards r))
    from (select public._pass_xp(p_uid, p_month) as xp) x;
$function$;

-- Sólo para cuentas registradas: a un invitado le devuelve null.
create or replace function public.get_my_pass()
returns jsonb language plpgsql stable security definer set search_path = '' as $function$
declare v_month date := public._season_month(now());
begin
  if auth.uid() is null then raise exception 'no autenticado'; end if;
  if public._season_number(v_month) < 1
     or exists (select 1 from auth.users u where u.id = auth.uid() and u.is_anonymous) then return null; end if;
  return public._pass_view(auth.uid(), v_month);
end;
$function$;

create or replace function public.claim_pass_reward(p_level integer)
returns jsonb language plpgsql security definer set search_path = '' as $function$
declare
  v_uid uuid := auth.uid();
  v_month date := public._season_month(now());
begin
  if v_uid is null then raise exception 'no autenticado'; end if;
  if public._season_number(v_month) < 1
     or exists (select 1 from auth.users u where u.id = v_uid and u.is_anonymous) then
    raise exception 'el pase no está disponible';
  end if;
  if p_level is null or p_level not between 1 and 20 then raise exception 'nivel inválido'; end if;
  if public._pass_xp(v_uid, v_month) / 50 < p_level then raise exception 'todavía no llegaste a ese nivel'; end if;
  perform public._grant_pass_level(v_uid, v_month, p_level);
  return public._pass_view(v_uid, v_month);
end;
$function$;

-- Lo que alguien ganó y no reclamó se le entrega al cerrar el mes.
create or replace function public._close_pass(p_month date)
returns void language plpgsql security definer set search_path = '' as $function$
declare r record;
begin
  if public._season_number(p_month) < 1 or p_month >= public._season_month(now()) then return; end if;
  for r in
    select j.profile_id, n.level
      from (select e.profile_id, least(public._pass_xp(e.profile_id, p_month) / 50, 20) as nivel
              from (select distinct o.profile_id from public.objective_game_events o
                     where o.processed_at >= p_month::timestamp at time zone 'America/Argentina/Buenos_Aires'
                       and o.processed_at < (p_month + interval '1 month') at time zone 'America/Argentina/Buenos_Aires') e) j
      cross join lateral generate_series(1, j.nivel) n(level)
     where not exists (select 1 from public.pass_claims c
                        where c.season_month = p_month and c.profile_id = j.profile_id and c.level = n.level)
  loop
    perform public._grant_pass_level(r.profile_id, p_month, r.level);
  end loop;
end;
$function$;

-- Un ratito después del cierre de la temporada (00:15 en Argentina).
select cron.schedule('trucazo-cierre-pase', '15 3 * * *',
  $$select public._close_pass((public._season_month(now()) - interval '1 month')::date)$$);

revoke all on function public._pass_xp(uuid, date) from public, anon, authenticated;
revoke all on function public._grant_pass_level(uuid, date, integer) from public, anon, authenticated;
revoke all on function public._pass_view(uuid, date) from public, anon, authenticated;
revoke all on function public._close_pass(date) from public, anon, authenticated;
revoke all on function public.get_my_pass() from public, anon;
revoke all on function public.claim_pass_reward(integer) from public, anon;
grant execute on function public.get_my_pass() to authenticated;
grant execute on function public.claim_pass_reward(integer) to authenticated;

commit;
