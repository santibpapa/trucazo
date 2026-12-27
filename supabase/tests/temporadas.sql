-- ============================================================
-- TRUCAZO — Pruebas de las temporadas (ranking mensual)
--
-- Ejecutar sólo contra una base LOCAL reconstruida:
--   psql -f supabase/tests/temporadas.sql
--
-- Cubre puntos y topes diarios, corte de mes en hora argentina, cierre único,
-- premios que no se compran y que un jugador no pueda tocar nada de esto.
-- ============================================================

\set ON_ERROR_STOP on
\pset footer off

begin;

-- 1 a 12: registrados. 20: invitado. 21: bot.
insert into auth.users (instance_id, id, aud, role, email, is_anonymous, created_at, updated_at)
select '00000000-0000-0000-0000-000000000000', ('5ea50000-0000-4000-a000-' || lpad(n::text, 12, '0'))::uuid,
       'authenticated', 'authenticated', 'temporada-' || n || '@ejemplo.test', n = 20, now(), now()
  from unnest(array[1,2,3,4,5,6,7,8,9,10,11,12,20,21]) n;
insert into public.profiles (id, username, coins, is_bot)
select ('5ea50000-0000-4000-a000-' || lpad(n::text, 12, '0'))::uuid, 'Temporada' || n, 1000, n = 21
  from unnest(array[1,2,3,4,5,6,7,8,9,10,11,12,20,21]) n
on conflict (id) do update set username = excluded.username, is_bot = excluded.is_bot, coins = excluded.coins;
update public.profiles set coins = 1000 where id::text like '5ea50000-%';

create function pg_temp.j(n integer) returns uuid language sql as
  $$select ('5ea50000-0000-4000-a000-' || lpad(n::text, 12, '0'))::uuid$$;

-- Una victoria de p_gana contra p_pierde, terminada en p_hora (hora argentina).
create function pg_temp.gana(p_gana integer, p_pierde integer, p_hora timestamp, p_modo text default 'persona')
returns void language plpgsql as $$
declare v_id uuid := gen_random_uuid();
begin
  insert into public.tables (id, name, creator_id, creator_username, opponent_id, opponent_username, bet, is_private, status)
  values (v_id, 'Temporada', pg_temp.j(p_gana), 'a', pg_temp.j(p_pierde), 'b', 10, false, 'finished');
  insert into public.games (id, player1_id, player2_id, player1_username, player2_username,
                            current_turn, mano_player, bet, status, winner_id)
  values (v_id, pg_temp.j(p_gana), pg_temp.j(p_pierde), 'a', 'b', pg_temp.j(p_gana), pg_temp.j(p_gana), 20,
          'finished', pg_temp.j(p_gana));
  insert into public.objective_game_events (game_id, profile_id, mode, won, opponent_id, processed_at)
  values (v_id, pg_temp.j(p_gana), p_modo, true, pg_temp.j(p_pierde), p_hora at time zone 'America/Argentina/Buenos_Aires');
  if p_pierde < 20 then
    insert into public.objective_game_events (game_id, profile_id, mode, won, opponent_id, processed_at)
    values (v_id, pg_temp.j(p_pierde), p_modo, false, pg_temp.j(p_gana), p_hora at time zone 'America/Argentina/Buenos_Aires');
  end if;
end; $$;

create function pg_temp.puntos(n integer, p_mes date) returns integer language sql as
  $$select coalesce((select points from public._season_table(p_mes) where profile_id = pg_temp.j(n)), 0)$$;

do $test$
declare v jsonb; n integer;
begin
  if public._season_number('2026-12-01') <> 0 or public._season_number('2027-01-01') <> 1
     or public._season_number('2028-02-01') <> 14 then raise exception 'numeración de temporadas'; end if;
  if public._season_month('2027-02-01 02:59+00') <> '2027-01-01'
     or public._season_month('2027-02-01 03:00+00') <> '2027-02-01' then raise exception 'el mes no corta en hora argentina'; end if;

  -- Cinco victorias el mismo día contra la misma persona: cuentan tres.
  for n in 1..5 loop perform pg_temp.gana(1, 2, '2027-01-10 12:00'::timestamp + n * interval '1 minute'); end loop;
  if pg_temp.puntos(1, '2027-01-01') <> 3 then raise exception 'tope por rival: %', pg_temp.puntos(1, '2027-01-01'); end if;
  -- Otro rival el mismo día y el mismo rival otro día vuelven a sumar.
  perform pg_temp.gana(1, 3, '2027-01-10 13:00');
  perform pg_temp.gana(1, 2, '2027-01-11 13:00', 'revancha');
  if pg_temp.puntos(1, '2027-01-01') <> 5 then raise exception 'otro rival u otro día no sumó'; end if;
  -- Suma lo mismo sea quien sea el rival, con un tope de cinco por día.
  perform pg_temp.gana(1, 21, '2027-01-12 10:00', 'bot');
  if pg_temp.puntos(1, '2027-01-01') <> 6 then raise exception 'bot'; end if;
  perform pg_temp.gana(1, 20, '2027-01-12 11:00');
  if pg_temp.puntos(1, '2027-01-01') <> 7 then raise exception 'invitado'; end if;
  for n in 4..8 loop perform pg_temp.gana(1, n, '2027-01-12 12:00'::timestamp + n * interval '1 minute'); end loop;
  if pg_temp.puntos(1, '2027-01-01') <> 10 then raise exception 'tope diario: %', pg_temp.puntos(1, '2027-01-01'); end if;
  -- Historia no suma.
  perform pg_temp.gana(1, 21, '2027-01-13 10:00', 'historia');
  if pg_temp.puntos(1, '2027-01-01') <> 10 then raise exception 'Historia sumó'; end if;
  -- Perder no resta ni alcanza para entrar a la tabla.
  if exists (select 1 from public._season_table('2027-01-01') where profile_id = pg_temp.j(2)) then
    raise exception 'entró alguien sin puntos'; end if;

  -- Fin de mes a las 23:59 argentinas es enero; un minuto después, febrero.
  perform pg_temp.gana(3, 4, '2027-01-31 23:59');
  perform pg_temp.gana(3, 4, '2027-02-01 00:00');
  if pg_temp.puntos(3, '2027-01-01') <> 1 or pg_temp.puntos(3, '2027-02-01') <> 1 then raise exception 'corte de mes'; end if;

  -- Doce con puntos: los premios llegan al décimo.
  for n in 4..12 loop
    perform pg_temp.gana(n, 2, '2027-01-20 11:00'::timestamp + n * interval '1 minute');
    perform pg_temp.gana(n, 3, '2027-01-21 11:00'::timestamp + n * interval '1 minute');
  end loop;

  -- 2 y 3 empatan en un punto: 2 llegó después, así que queda último.
  perform pg_temp.gana(2, 21, '2027-01-31 23:59:30', 'bot');

  v := public._season_view(pg_temp.j(2), '2027-01-01');
  if (v->>'number')::int <> 1 or v->'players'->0->>'id' <> pg_temp.j(1)::text
     or jsonb_array_length(v->'players') <> 12 or (v->'me'->>'rank')::int <> 12
     or v->'previous' <> 'null'::jsonb then raise exception 'vista de temporada: %', v; end if;
end $test$;

-- El cierre se niega a cerrar un mes en curso o anterior a la Temporada 1.
do $test$
begin
  perform public._close_season(public._season_month(now()));
  perform public._close_season('2026-11-01');
  if exists (select 1 from public.season_results) then raise exception 'cerró un mes que no correspondía'; end if;
end $test$;

-- Para cerrar enero de 2027 sin depender de la fecha en que corre la prueba, se
-- simula que ya es febrero. El reemplazo se deshace con el rollback final.
create or replace function public._season_month(p_at timestamptz)
returns date language sql stable set search_path = '' as $$select '2027-02-01'::date$$;

do $test$
declare v jsonb; v_antes integer;
begin
  perform public._close_season('2027-01-01');
  select count(*) into v_antes from public.season_results;
  if v_antes <> 12 then raise exception 'la tabla final tiene % filas', v_antes; end if;
  -- Una partida que apareciera después no cambia lo cerrado, ni premia dos veces.
  perform pg_temp.gana(12, 5, '2027-01-25 10:00');
  perform public._close_season('2027-01-01');
  if (select points from public.season_results where profile_id = pg_temp.j(12)) <> 2
     or (select count(*) from public.season_results) <> 12 then raise exception 'el cierre no quedó congelado'; end if;

  if (select array_agg(frame_slug) from public.profile_frames where profile_id = pg_temp.j(1)) <> array['temporada_campeon']
     or (select count(*) from public.profile_frames where frame_slug = 'temporada_podio' and profile_id::text like '5ea50000-%') <> 2
     or (select count(*) from public.profile_medals where medal_slug = 'temporada_top10') <> 10
     or exists (select 1 from public.profile_medals where medal_slug = 'temporada_top10' and profile_id = pg_temp.j(2)) then
    raise exception 'premios mal entregados'; end if;

  v := public._season_view(pg_temp.j(1), '2027-02-01');
  if (v->>'number')::int <> 2 or v->'me' <> 'null'::jsonb or jsonb_array_length(v->'players') <> 1
     or (v->'previous'->>'number')::int <> 1 or v->'previous'->'podium'->0->>'username' <> 'Temporada1'
     or jsonb_array_length(v->'previous'->'podium') <> 3 then raise exception 'temporada nueva: %', v; end if;
end $test$;

-- Como jugador que no ganó nada: no ve ni consigue los marcos, y no toca la tabla.
grant execute on function pg_temp.j(integer) to authenticated;
select set_config('request.jwt.claim.sub', '5ea50000-0000-4000-a000-000000000002', true) \gset
set local role authenticated;
do $test$
declare v_sql text; v_paso boolean;
begin
  if exists (select 1 from public.frames where exclusive) then raise exception 've marcos que no ganó'; end if;
  if not exists (select 1 from public.frames where slug = 'oro') then raise exception 'perdió los marcos comunes'; end if;
  -- La base local da permiso amplio sobre las tablas: lo que protege es la RLS.
  begin
    if exists (select 1 from public.season_results) then raise exception 'lee la tabla final directo'; end if;
  exception when insufficient_privilege then null; end;
  foreach v_sql in array array[
    $$select public.buy_frame('temporada_campeon')$$,
    $$select public.set_active_frame('temporada_campeon')$$,
    $$select public._close_season('2027-01-01')$$,
    $$select public._season_view('5ea50000-0000-4000-a000-000000000001', '2027-01-01')$$
  ] loop
    v_paso := true;
    begin execute v_sql; exception when others then v_paso := false; end;
    if v_paso then raise exception 'se pudo: %', v_sql; end if;
  end loop;
  if (public.get_season_ranking()->>'number')::int <> 2 then raise exception 'get_season_ranking'; end if;
  if (public.get_my_season()->>'points')::int <> 0 then raise exception 'get_my_season sin puntos'; end if;
end $test$;
reset role;

-- El campeón sí lo ve y lo usa.
select set_config('request.jwt.claim.sub', '5ea50000-0000-4000-a000-000000000001', true) \gset
set local role authenticated;
do $test$
begin
  if (select count(*) from public.frames where exclusive) <> 1 then raise exception 'el campeón no ve su marco'; end if;
  perform public.set_active_frame('temporada_campeon');
end $test$;
reset role;

rollback;

\echo '✅ Temporadas: todo bien.'
