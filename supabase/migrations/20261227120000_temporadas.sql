-- ============================================================
-- TEMPORADAS: ranking mensual que arranca de cero, con premio
--
-- Los puntos NO se guardan: se calculan de objective_game_events, que ya tiene
-- una fila por jugador registrado y partida 1v1 válida. Así no se toca el final
-- de la partida y un reintento no puede sumar dos veces.
--
-- Reglas (espejadas en el texto de src/app/ranking/SeasonRanking.tsx):
--   - Cada victoria 1 contra 1 online suma 1 punto, sea quien sea el rival.
--   - Por día suman hasta 5 victorias, y hasta 3 contra el mismo rival.
--   - Si hay empate, va primero quien llegó antes a esos puntos.
--   - Historia no cuenta (tiene su propio ranking) y parejas tampoco.
--
-- Al cambiar el mes en Argentina, un cron guarda la tabla final y entrega los
-- premios. La Temporada 1 es enero de 2027.
-- ============================================================

begin;

-- ---------- Premios: marcos que no se venden y medalla ----------
alter table public.frames add column if not exists exclusive boolean not null default false;

-- Un marco exclusivo sólo aparece en la Tienda de quien lo ganó. El precio es
-- mayor que cero para que set_active_frame siga exigiendo tenerlo.
insert into public.frames (slug, name, description, price, sort_order, exclusive) values
  ('temporada_campeon', 'Campeón de temporada', 'Sólo para quien terminó primero en una temporada.', 1, 20, true),
  ('temporada_podio',   'Podio de temporada',   'Sólo para quienes terminaron segundos o terceros.', 1, 21, true)
on conflict (slug) do nothing;

drop policy if exists "frames_select_all" on public.frames;
create policy "frames_select_all" on public.frames
  for select to public using (
    not exclusive or exists (
      select 1 from public.profile_frames pf
       where pf.frame_slug = frames.slug and pf.profile_id = (select auth.uid())
    )
  );

insert into public.medals (slug, name, description, emoji, kind, sort_order) values
  ('temporada_top10', 'Top 10 de temporada', 'Terminaste una temporada entre los 10 mejores.', '🏅', 'event', 13)
on conflict (slug) do nothing;

-- Igual que antes, más el rechazo de los marcos exclusivos.
create or replace function public.buy_frame(p_slug text)
returns json
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  uid     uuid := auth.uid();
  f       frames%rowtype;
  v_coins integer;
begin
  if uid is null then raise exception 'no autenticado'; end if;

  select * into f from frames where slug = p_slug;
  if not found then raise exception 'marco no encontrado'; end if;
  if f.exclusive then raise exception 'este marco no se vende: se gana en las temporadas'; end if;
  if f.price <= 0 then raise exception 'este marco es gratis, no hace falta comprarlo'; end if;

  -- Lock del perfil: evita comprar dos veces o gastar de más en simultáneo
  select coins into v_coins from profiles where id = uid for update;
  if not found then raise exception 'perfil no encontrado'; end if;

  if exists (select 1 from profile_frames where profile_id = uid and frame_slug = p_slug) then
    raise exception 'ya tenés este marco';
  end if;
  if v_coins < f.price then
    raise exception 'no te alcanzan las monedas';
  end if;

  update profiles
     set coins = coins - f.price,
         active_frame = p_slug          -- lo recién comprado queda en uso
   where id = uid;

  insert into profile_frames (profile_id, frame_slug) values (uid, p_slug);

  return json_build_object('coins', v_coins - f.price, 'active_frame', p_slug);
end;
$function$;

-- ---------- Tabla final de cada temporada ----------
create table if not exists public.season_results (
  season_month date not null,
  profile_id   uuid not null references public.profiles(id) on delete cascade,
  rank         integer not null check (rank > 0),
  points       integer not null check (points > 0),
  won          integer not null,
  played       integer not null,
  primary key (season_month, profile_id)
);
create index if not exists season_results_profile_idx on public.season_results(profile_id);
alter table public.season_results enable row level security;
revoke all on table public.season_results from public, anon, authenticated;
grant all on table public.season_results to service_role;

create index if not exists objective_game_events_time_idx
  on public.objective_game_events(processed_at);

-- ---------- Cálculo ----------
-- El mes (primer día) en curso según la hora argentina.
create or replace function public._season_month(p_at timestamptz)
returns date language sql stable set search_path = '' as $function$
  select date_trunc('month', p_at at time zone 'America/Argentina/Buenos_Aires')::date;
$function$;

-- Enero de 2027 = 1. Cero o menos: todavía no había temporadas.
create or replace function public._season_number(p_month date)
returns integer language sql immutable set search_path = '' as $function$
  select ((extract(year from p_month) - 2027) * 12 + extract(month from p_month))::integer;
$function$;

create or replace function public._season_table(p_month date)
returns table (profile_id uuid, rank integer, points integer, won integer, played integer)
language sql stable security definer set search_path = '' as $function$
  with victorias as (
    -- Orden del día contra el mismo rival.
    select e.profile_id, e.game_id, e.processed_at,
           (e.processed_at at time zone 'America/Argentina/Buenos_Aires')::date as dia,
           row_number() over (
             partition by e.profile_id, e.opponent_id,
                          (e.processed_at at time zone 'America/Argentina/Buenos_Aires')::date
             order by e.processed_at, e.game_id) as con_el_rival
      from public.objective_game_events e
     where e.won and e.mode <> 'historia'
       and e.processed_at >= p_month::timestamp at time zone 'America/Argentina/Buenos_Aires'
       and e.processed_at < (p_month + interval '1 month') at time zone 'America/Argentina/Buenos_Aires'
  ), validas as (
    select v.*, row_number() over (partition by v.profile_id, v.dia order by v.processed_at, v.game_id) as del_dia
      from victorias v where v.con_el_rival <= 3
  ), puntos as (
    select v.profile_id, count(*)::integer as points, max(v.processed_at) as ultimo
      from validas v where v.del_dia <= 5 group by v.profile_id
  ), sumas as (
    select p.profile_id, p.points, p.ultimo,
           count(*) filter (where e.won)::integer as won, count(*)::integer as played
      from puntos p join public.objective_game_events e on e.profile_id = p.profile_id
     where e.mode <> 'historia'
       and e.processed_at >= p_month::timestamp at time zone 'America/Argentina/Buenos_Aires'
       and e.processed_at < (p_month + interval '1 month') at time zone 'America/Argentina/Buenos_Aires'
     group by p.profile_id, p.points, p.ultimo
  )
  select s.profile_id,
         row_number() over (order by s.points desc, s.ultimo, s.profile_id)::integer,
         s.points, s.won, s.played
    from sumas s;
$function$;

-- ---------- Cierre y premios (idempotente) ----------
create or replace function public._close_season(p_month date)
returns void language plpgsql security definer set search_path = '' as $function$
begin
  if public._season_number(p_month) < 1 or p_month >= public._season_month(now()) then return; end if;
  perform pg_advisory_xact_lock(hashtextextended('trucazo:cierre-temporada', 0));
  if exists (select 1 from public.season_results r where r.season_month = p_month) then return; end if;

  insert into public.season_results (season_month, profile_id, rank, points, won, played)
  select p_month, t.profile_id, t.rank, t.points, t.won, t.played from public._season_table(p_month) t;

  insert into public.profile_frames (profile_id, frame_slug)
  select r.profile_id, case when r.rank = 1 then 'temporada_campeon' else 'temporada_podio' end
    from public.season_results r where r.season_month = p_month and r.rank <= 3
  on conflict do nothing;

  insert into public.profile_medals (profile_id, medal_slug)
  select r.profile_id, 'temporada_top10'
    from public.season_results r where r.season_month = p_month and r.rank <= 10
  on conflict do nothing;
end;
$function$;

-- Todos los días a las 03:05 UTC (00:05 en Argentina). Sólo hace algo el primer
-- día del mes; si ese día falla, lo resuelve al siguiente.
select cron.schedule('trucazo-cierre-temporada', '5 3 * * *',
  $$select public._close_season((public._season_month(now()) - interval '1 month')::date)$$);

-- ---------- Lectura ----------
create or replace function public._season_view(p_uid uuid, p_month date)
returns jsonb language sql stable security definer set search_path = '' as $function$
  with tabla as materialized (select * from public._season_table(p_month)),
  filas as (
    select t.rank, t.profile_id = p_uid as me, jsonb_build_object(
             'id', p.id, 'username', p.username, 'avatar_url', p.avatar_url,
             'active_frame', p.active_frame, 'medal', public.active_medal_for(p.id),
             'rank', t.rank, 'points', t.points, 'won', t.won, 'played', t.played) as fila
      from tabla t join public.profiles p on p.id = t.profile_id
     where t.rank <= 50 or t.profile_id = p_uid
  ), anterior as (
    select max(r.season_month) as mes from public.season_results r where r.season_month < p_month
  )
  select jsonb_build_object(
    'number', public._season_number(p_month),
    'month', p_month,
    'ends_at', (p_month + interval '1 month') at time zone 'America/Argentina/Buenos_Aires',
    'players', coalesce((select jsonb_agg(f.fila order by f.rank) from filas f where f.rank <= 50), '[]'::jsonb),
    'me', (select f.fila from filas f where f.me),
    'previous', (select jsonb_build_object(
        'number', public._season_number(a.mes),
        'podium', (select jsonb_agg(jsonb_build_object('rank', r.rank, 'username', p.username) order by r.rank)
                     from public.season_results r join public.profiles p on p.id = r.profile_id
                    where r.season_month = a.mes and r.rank <= 3))
      from anterior a where a.mes is not null)
  );
$function$;

-- La pantalla de ranking. Devuelve null si todavía no empezó la Temporada 1.
create or replace function public.get_season_ranking()
returns jsonb language plpgsql stable security definer set search_path = '' as $function$
declare v_month date := public._season_month(now());
begin
  if auth.uid() is null then raise exception 'no autenticado'; end if;
  if public._season_number(v_month) < 1 then return null; end if;
  return public._season_view(auth.uid(), v_month);
end;
$function$;

-- El renglón del lobby: número, cierre y lo propio.
create or replace function public.get_my_season()
returns jsonb language plpgsql stable security definer set search_path = '' as $function$
declare v_month date := public._season_month(now());
begin
  if auth.uid() is null then raise exception 'no autenticado'; end if;
  if public._season_number(v_month) < 1 then return null; end if;
  return jsonb_build_object(
    'number', public._season_number(v_month),
    'ends_at', (v_month + interval '1 month') at time zone 'America/Argentina/Buenos_Aires')
    || coalesce((select jsonb_build_object('rank', t.rank, 'points', t.points)
                   from public._season_table(v_month) t where t.profile_id = auth.uid()),
                jsonb_build_object('rank', null, 'points', 0));
end;
$function$;

revoke all on function public._season_month(timestamptz) from public, anon, authenticated;
revoke all on function public._season_number(date) from public, anon, authenticated;
revoke all on function public._season_table(date) from public, anon, authenticated;
revoke all on function public._close_season(date) from public, anon, authenticated;
revoke all on function public._season_view(uuid, date) from public, anon, authenticated;
revoke all on function public.get_season_ranking() from public, anon;
revoke all on function public.get_my_season() from public, anon;
grant execute on function public.get_season_ranking() to authenticated;
grant execute on function public.get_my_season() to authenticated;

commit;
