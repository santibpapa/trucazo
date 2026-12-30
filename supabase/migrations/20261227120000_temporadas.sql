-- ============================================================
-- TEMPORADAS: ranking mensual que arranca de cero, con rangos, premios y rachas
--
-- Reglas (espejadas en src/lib/season.ts y en el texto de SeasonRanking.tsx):
--   - Ganar un 1 contra 1 online suma 20 puntos, sea quien sea el rival.
--   - Perder resta según el rango: 5, 10, 15, 20 o 25. Nunca se baja de cero.
--   - Contra el mismo rival cuentan las primeras 5 partidas del día. Los
--     invitados cuentan como un solo rival: abrir uno nuevo no cuesta nada.
--   - Irse y no volver cuenta como perder, aunque la partida quede anulada.
--   - Historia y parejas no cuentan.
--
-- La racha (victorias seguidas) no depende del mes ni de los topes.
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

-- ---------- Estado vivo ----------
create table if not exists public.season_points (
  season_month date not null,
  profile_id   uuid not null references public.profiles(id) on delete cascade,
  points       integer not null default 0 check (points >= 0),
  won          integer not null default 0,
  played       integer not null default 0,
  reached_at   timestamptz not null default now(),   -- cuándo llegó a los puntos que tiene
  primary key (season_month, profile_id)
);
create index if not exists season_points_profile_idx on public.season_points(profile_id);

-- Una fila por jugador y partida: evita sumar dos veces y cuenta el tope diario.
create table if not exists public.season_games (
  game_id     uuid not null references public.games(id) on delete cascade,
  profile_id  uuid not null references public.profiles(id) on delete cascade,
  opponent_id uuid references public.profiles(id) on delete set null,  -- null: invitado
  local_date  date not null,
  won         boolean not null,
  delta       integer not null default 0,
  primary key (game_id, profile_id)
);
create index if not exists season_games_day_idx on public.season_games(profile_id, local_date);
create index if not exists season_games_opponent_idx on public.season_games(opponent_id);

create table if not exists public.player_streaks (
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  wins       integer not null default 0 check (wins >= 0)
);

alter table public.season_points enable row level security;
alter table public.season_games enable row level security;
alter table public.player_streaks enable row level security;
revoke all on table public.season_points, public.season_games, public.player_streaks from public, anon, authenticated;
grant all on table public.season_points, public.season_games, public.player_streaks to service_role;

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

-- Rango de 1 a 5: Baraja, Envido, Truco, Retruco y Vale Cuatro.
create or replace function public._season_tier(p_points integer)
returns integer language sql immutable set search_path = '' as $function$
  select case when p_points >= 700 then 5 when p_points >= 400 then 4
              when p_points >= 200 then 3 when p_points >= 60 then 2 else 1 end;
$function$;

create or replace function public._season_table(p_month date)
returns table (profile_id uuid, rank integer, points integer, won integer, played integer)
language sql stable security definer set search_path = '' as $function$
  select s.profile_id,
         row_number() over (order by s.points desc, s.reached_at, s.profile_id)::integer,
         s.points, s.won, s.played
    from public.season_points s join public.profiles p on p.id = s.profile_id
   where s.season_month = p_month and s.points > 0 and not p.is_bot;
$function$;

-- ---------- Resultado de cada partida ----------
create or replace function public._record_season_game(p_game public.games, p_at timestamptz)
returns void language plpgsql security definer set search_path = '' as $function$
declare
  v_month date := public._season_month(p_at);
  v_day date := (p_at at time zone 'America/Argentina/Buenos_Aires')::date;
  -- ¿Se llegó a jugar? Una mesa donde nadie tiró una carta no premia a nadie.
  v_started boolean := coalesce(jsonb_array_length(p_game.played_cards), 0) > 0
                       or p_game.hand_number > 1 or p_game.player1_score + p_game.player2_score > 0;
  v_uid uuid;
  v_opponent uuid;
  v_bot boolean;
  v_won boolean;
  v_delta integer;
  v_points integer;
  v_diff integer;
  -- Rango de cada uno ANTES de esta partida. Un invitado cuenta como Baraja.
  v_tier1 integer;
  v_tier2 integer;
begin
  if p_game.campaign_rival_id is not null then return; end if;
  if p_game.winner_id is null and not v_started then return; end if;

  -- Primero se crean y traban las dos filas: así el rango del rival es el de antes
  -- de esta partida, y no el que le quedó recién.
  if public._season_number(v_month) >= 1 then
    insert into public.season_points (season_month, profile_id)
    select v_month, p.id from public.profiles p
      join auth.users u on u.id = p.id and not coalesce(u.is_anonymous, false)
     where p.id in (p_game.player1_id, p_game.player2_id) order by p.id
    on conflict do nothing;
    perform 1 from public.season_points s
     where s.season_month = v_month and s.profile_id in (p_game.player1_id, p_game.player2_id)
     order by s.profile_id for update;
  end if;
  select public._season_tier(coalesce(max(s.points) filter (where s.profile_id = p_game.player1_id), 0)),
         public._season_tier(coalesce(max(s.points) filter (where s.profile_id = p_game.player2_id), 0))
    into v_tier1, v_tier2
    from public.season_points s
   where s.season_month = v_month and s.profile_id in (p_game.player1_id, p_game.player2_id);

  -- Siempre en el mismo orden, para que dos partidas simultáneas no se traben.
  foreach v_uid in array array[least(p_game.player1_id, p_game.player2_id), greatest(p_game.player1_id, p_game.player2_id)] loop
    select p.is_bot into v_bot from public.profiles p join auth.users u on u.id = p.id
     where p.id = v_uid and not coalesce(u.is_anonymous, false);
    if not found then continue; end if;                          -- invitado
    v_won := coalesce(p_game.winner_id = v_uid, false);
    if v_won and not v_started then continue; end if;            -- el otro ni empezó
    if p_game.winner_id is null and v_bot then continue; end if; -- el bot no se fue: se fue el otro

    v_opponent := case when v_uid = p_game.player1_id then p_game.player2_id else p_game.player1_id end;
    if exists (select 1 from auth.users u where u.id = v_opponent and u.is_anonymous) then v_opponent := null; end if;

    insert into public.season_games (game_id, profile_id, opponent_id, local_date, won)
    values (p_game.id, v_uid, v_opponent, v_day, v_won) on conflict do nothing;
    if not found then continue; end if;

    insert into public.player_streaks as s (profile_id, wins) values (v_uid, v_won::integer)
    on conflict (profile_id) do update set wins = case when v_won then s.wins + 1 else 0 end;

    if public._season_number(v_month) < 1 then continue; end if;

    select s.points into v_points from public.season_points s
     where s.season_month = v_month and s.profile_id = v_uid;
    -- Rangos que el rival está por encima (o por debajo, en negativo): de -4 a 4.
    v_diff := case when v_uid = p_game.player1_id then v_tier2 - v_tier1 else v_tier1 - v_tier2 end;

    v_delta := case
      when (select count(*) from public.season_games g
             where g.profile_id = v_uid and g.local_date = v_day
               and g.opponent_id is not distinct from v_opponent) > 5 then 0
      when v_won then 20 + 4 * v_diff
      else -least(v_points, 14 - 3 * v_diff) end;

    update public.season_points s
       set points = s.points + v_delta, played = s.played + 1, won = s.won + v_won::integer,
           reached_at = case when v_delta <> 0 then p_at else s.reached_at end
     where s.season_month = v_month and s.profile_id = v_uid;
    update public.season_games g set delta = v_delta where g.game_id = p_game.id and g.profile_id = v_uid;
  end loop;
end;
$function$;

create or replace function public.record_season_on_game_finished()
returns trigger language plpgsql security definer set search_path = '' as $function$
begin
  -- Un problema con los puntos nunca puede impedir que la partida termine.
  begin
    perform public._record_season_game(new, now());
  exception when others then
    raise warning 'temporada: no se pudo anotar la partida %: %', new.id, sqlerrm;
  end;
  return null;
end;
$function$;

drop trigger if exists trg_record_season on public.games;
create trigger trg_record_season
after update of status on public.games
for each row when (new.status = 'finished' and old.status is distinct from 'finished')
execute function public.record_season_on_game_finished();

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
             'rank', t.rank, 'tier', public._season_tier(t.points), 'points', t.points, 'won', t.won, 'played', t.played) as fila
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
declare
  v_month date := public._season_month(now());
  v_points integer;
begin
  if auth.uid() is null then raise exception 'no autenticado'; end if;
  if public._season_number(v_month) < 1 then return null; end if;
  select s.points into v_points from public.season_points s
   where s.season_month = v_month and s.profile_id = auth.uid();
  return jsonb_build_object(
    'number', public._season_number(v_month),
    'ends_at', (v_month + interval '1 month') at time zone 'America/Argentina/Buenos_Aires',
    'points', coalesce(v_points, 0),
    'tier', public._season_tier(coalesce(v_points, 0)),
    'rank', (select t.rank from public._season_table(v_month) t where t.profile_id = auth.uid()));
end;
$function$;

-- Rango y racha de quienes abrieron mesa. Los invitados no tienen rango.
create or replace function public.get_player_badges(p_ids uuid[])
returns table (id uuid, tier integer, streak integer)
language plpgsql stable security definer set search_path = '' as $function$
declare v_month date := public._season_month(now());
begin
  if auth.uid() is null then raise exception 'no autenticado'; end if;
  return query
    select p.id,
           case when public._season_number(v_month) >= 1 then public._season_tier(coalesce(sp.points, 0)) end,
           coalesce(st.wins, 0)
      from public.profiles p
      join auth.users u on u.id = p.id and not coalesce(u.is_anonymous, false)
      left join public.season_points sp on sp.profile_id = p.id and sp.season_month = v_month
      left join public.player_streaks st on st.profile_id = p.id
     where p.id = any (p_ids[1:100]);
end;
$function$;

-- El correo del podio habla del ranking histórico, que deja de verse. Queda en
-- pausa; se reactiva con is_active = true.
update public.ranking_email_campaign set is_active = false, updated_at = now() where id;

revoke all on function public._season_month(timestamptz) from public, anon, authenticated;
revoke all on function public._season_number(date) from public, anon, authenticated;
revoke all on function public._season_table(date) from public, anon, authenticated;
revoke all on function public._close_season(date) from public, anon, authenticated;
revoke all on function public._season_view(uuid, date) from public, anon, authenticated;
revoke all on function public._season_tier(integer) from public, anon, authenticated;
revoke all on function public._record_season_game(public.games, timestamptz) from public, anon, authenticated;
revoke all on function public.record_season_on_game_finished() from public, anon, authenticated;
revoke all on function public.get_player_badges(uuid[]) from public, anon;
grant execute on function public.get_player_badges(uuid[]) to authenticated;
revoke all on function public.get_season_ranking() from public, anon;
revoke all on function public.get_my_season() from public, anon;
grant execute on function public.get_season_ranking() to authenticated;
grant execute on function public.get_my_season() to authenticated;

commit;
