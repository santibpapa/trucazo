-- ============================================================
-- TRUCAZO — Pruebas de las temporadas (ranking mensual)
--
-- Ejecutar sólo contra una base LOCAL reconstruida:
--   psql -f supabase/tests/temporadas.sql
--
-- Cubre puntos, pérdida, rangos, tope por rival, abandono, rachas, corte de mes
-- en hora argentina, cierre único, premios que no se compran, el pase de batalla
-- y que un jugador no pueda tocar nada de esto.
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

-- Una partida entre dos, terminada en p_hora (hora argentina). p_modo 'anulada':
-- los dos se fueron; 'sin_jugar': nadie llegó a tirar una carta; 'historia'.
create function pg_temp.gana(p_gana integer, p_pierde integer, p_hora timestamp, p_modo text default 'persona')
returns void language plpgsql as $$
declare v_id uuid := gen_random_uuid(); g public.games; v_at timestamptz := p_hora at time zone 'America/Argentina/Buenos_Aires';
begin
  insert into public.tables (id, name, creator_id, creator_username, opponent_id, opponent_username, bet, is_private, status)
  values (v_id, 'Temporada', pg_temp.j(p_gana), 'a', pg_temp.j(p_pierde), 'b', 10, false, 'finished');
  insert into public.games (id, player1_id, player2_id, player1_username, player2_username,
                            current_turn, mano_player, bet, status, winner_id, played_cards)
  values (v_id, pg_temp.j(p_gana), pg_temp.j(p_pierde), 'a', 'b', pg_temp.j(p_gana), pg_temp.j(p_gana), 20, 'finished',
          case when p_modo <> 'anulada' then pg_temp.j(p_gana) end,
          case when p_modo = 'sin_jugar' then '[]'::jsonb else '[{}]'::jsonb end)
  returning * into g;
  if p_modo = 'historia' then g.campaign_rival_id := gen_random_uuid(); end if;
  perform public._record_season_game(g, v_at);
  perform public._record_season_game(g, v_at);  -- un reintento no suma dos veces
end; $$;

create function pg_temp.puntos(n integer, p_mes date) returns integer language sql as
  $$select coalesce((select points from public.season_points where season_month = p_mes and profile_id = pg_temp.j(n)), 0)$$;
create function pg_temp.racha(n integer) returns integer language sql as
  $$select coalesce((select wins from public.player_streaks where profile_id = pg_temp.j(n)), 0)$$;
create function pg_temp.es(p_real integer, p_esperado integer, p_que text) returns void language plpgsql as
  $$begin if p_real is distinct from p_esperado then raise exception '%: % (esperaba %)', p_que, p_real, p_esperado; end if; end$$;

do $test$
declare v jsonb; n integer;
begin
  if public._season_number('2026-12-01') <> 0 or public._season_number('2027-01-01') <> 1
     or public._season_number('2028-02-01') <> 14 then raise exception 'numeración de temporadas'; end if;
  if public._season_month('2027-02-01 02:59+00') <> '2027-01-01'
     or public._season_month('2027-02-01 03:00+00') <> '2027-02-01' then raise exception 'el mes no corta en hora argentina'; end if;

  if (select array_agg(public._season_tier(x) order by x) from unnest(array[0,59,60,199,200,399,400,699,700]) x)
     <> array[1,1,2,2,3,3,4,4,5] then raise exception 'rangos'; end if;

  -- Siete victorias el mismo día contra la misma persona: cuentan cinco, para los dos.
  update public.season_points set points = 0;
  perform pg_temp.gana(2, 9, '2027-01-09 12:00');
  for n in 1..7 loop perform pg_temp.gana(1, 2, '2027-01-10 12:00'::timestamp + n * interval '1 minute'); end loop;
  -- Tres victorias de Baraja a Baraja (60) y dos ya en Envido contra Baraja (16 cada una).
  perform pg_temp.es(pg_temp.puntos(1, '2027-01-01'), 92, 'tope por rival');
  perform pg_temp.es(pg_temp.puntos(2, '2027-01-01'), 0, 'perder resta y no baja de cero');
  perform pg_temp.es(pg_temp.racha(1), 7, 'la racha no tiene tope');
  perform pg_temp.es(pg_temp.racha(2), 0, 'perder corta la racha');
  -- Mismo rango, mismos puntos, sea quien sea el rival; otro día el mismo rival vuelve a contar.
  perform pg_temp.gana(1, 21, '2027-01-10 14:00');
  perform pg_temp.gana(1, 20, '2027-01-10 15:00');
  perform pg_temp.gana(1, 2, '2027-01-11 13:00');
  perform pg_temp.es(pg_temp.puntos(1, '2027-01-01'), 140, 'mismo valor para todos los rivales');
  -- La diferencia de rango, en los dos sentidos. El rival es 21, 6 o 7: no cambia nada.
  declare c record; v_rival integer;
  begin
    foreach v_rival in array array[21, 6, 7] loop
      for c in select * from (values
        (0, 1000, 36, -26), (1000, 1000, 20, -14), (1000, 0, 4, 0), (100, 250, 24, -17),
        (450, 250, 16, -11), (250, 1000, 28, -20), (1000, 60, 8, -5)
      ) x(gana, pierde, suma, resta) loop
        insert into public.season_points (season_month, profile_id, points)
        values ('2027-01-01', pg_temp.j(8), c.gana), ('2027-01-01', pg_temp.j(v_rival), c.pierde)
        on conflict (season_month, profile_id) do update set points = excluded.points;
        delete from public.season_games where profile_id in (pg_temp.j(8), pg_temp.j(v_rival));
        perform pg_temp.gana(8, v_rival, '2027-01-20 12:00');
        perform pg_temp.es(pg_temp.puntos(8, '2027-01-01') - c.gana, c.suma, format('ganar con %s contra %s', c.gana, c.pierde));
        perform pg_temp.es(pg_temp.puntos(v_rival, '2027-01-01') - c.pierde, c.resta, format('perder con %s contra %s', c.pierde, c.gana));
      end loop;
    end loop;
    update public.season_points set points = 0 where profile_id in (pg_temp.j(6), pg_temp.j(7), pg_temp.j(8), pg_temp.j(21));
  end;
  -- De acá en adelante los rivales están en Baraja.
  perform pg_temp.gana(21, 1, '2027-01-12 10:00');
  perform pg_temp.es(pg_temp.puntos(1, '2027-01-01'), 123, 'perder contra alguien más bajo');
  for n in 3..5 loop perform pg_temp.gana(1, n, '2027-01-12 11:00'::timestamp + n * interval '1 minute'); end loop;
  perform pg_temp.gana(6, 1, '2027-01-12 12:00');
  perform pg_temp.es(pg_temp.puntos(1, '2027-01-01'), 154, 'ganar y perder contra rivales más bajos');
  -- Irse contra un bot anula la partida, pero cuenta como perder. El bot no pierde.
  n := pg_temp.puntos(21, '2027-01-01');
  perform pg_temp.gana(1, 3, '2027-01-13 09:00');
  perform pg_temp.gana(1, 21, '2027-01-13 10:00', 'anulada');
  perform pg_temp.es(pg_temp.puntos(1, '2027-01-01'), 153, 'abandonar');
  perform pg_temp.es(pg_temp.racha(1), 0, 'abandonar corta la racha');
  perform pg_temp.es(pg_temp.puntos(21, '2027-01-01'), n, 'el bot no abandona');
  -- Irse antes de la primera carta: el que se fue pierde y el otro no suma.
  perform pg_temp.gana(6, 1, '2027-01-13 11:00', 'sin_jugar');
  perform pg_temp.es(pg_temp.puntos(1, '2027-01-01'), 136, 'irse antes de jugar');
  perform pg_temp.es(pg_temp.puntos(6, '2027-01-01'), 24, 'ganar sin jugar no suma');
  -- Historia no cuenta, y un invitado no tiene puntos.
  perform pg_temp.gana(1, 21, '2027-01-13 12:00', 'historia');
  perform pg_temp.es(pg_temp.puntos(1, '2027-01-01'), 136, 'Historia');
  if exists (select 1 from public.season_points where profile_id = pg_temp.j(20)) then raise exception 'invitado con puntos'; end if;
  -- Los invitados cuentan como un solo rival.
  for n in 1..6 loop perform pg_temp.gana(12, 20, '2027-01-14 12:00'::timestamp + n * interval '1 minute'); end loop;
  perform pg_temp.es(pg_temp.puntos(12, '2027-01-01'), 92, 'tope con invitados');

  -- Fin de mes a las 23:59 argentinas es enero; un minuto después, febrero.
  perform pg_temp.gana(11, 4, '2027-01-31 23:59');
  perform pg_temp.gana(11, 4, '2027-02-01 00:00');
  perform pg_temp.es(pg_temp.puntos(11, '2027-01-01'), 20, 'enero');
  perform pg_temp.es(pg_temp.puntos(11, '2027-02-01'), 20, 'febrero');

  -- Tabla final conocida: 1 es primero y así hasta 12. El bot queda afuera aunque tenga más.
  insert into public.season_points (season_month, profile_id, points, won, played)
  select '2027-01-01', pg_temp.j(x), case when x = 21 then 5000 else 1000 - x * 10 end, 1, 1
    from unnest(array[1,2,3,4,5,6,7,8,9,10,11,12,21]) x
  on conflict (season_month, profile_id) do update set points = excluded.points;

  v := public._season_view(pg_temp.j(12), '2027-01-01');
  if (v->>'number')::int <> 1 or v->'players'->0->>'id' <> pg_temp.j(1)::text
     or jsonb_array_length(v->'players') <> 12 or (v->'me'->>'rank')::int <> 12
     or (v->'me'->>'tier')::int <> 5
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
  update public.season_points set points = 9999 where profile_id = pg_temp.j(12) and season_month = '2027-01-01';
  perform public._close_season('2027-01-01');
  if (select points from public.season_results where profile_id = pg_temp.j(12)) <> 880
     or (select count(*) from public.season_results) <> 12 then raise exception 'el cierre no quedó congelado'; end if;

  if (select array_agg(frame_slug) from public.profile_frames where profile_id = pg_temp.j(1)) <> array['temporada_campeon']
     or (select count(*) from public.profile_frames where frame_slug = 'temporada_podio' and profile_id::text like '5ea50000-%') <> 2
     or (select count(*) from public.profile_medals where medal_slug = 'temporada_top10') <> 10
     or exists (select 1 from public.profile_medals where medal_slug = 'temporada_top10' and profile_id = pg_temp.j(11)) then
    raise exception 'premios mal entregados'; end if;

  v := public._season_view(pg_temp.j(1), '2027-02-01');
  if (v->>'number')::int <> 2 or v->'me' <> 'null'::jsonb or jsonb_array_length(v->'players') <> 1
     or (v->'previous'->>'number')::int <> 1 or v->'previous'->'podium'->0->>'username' <> 'Temporada1'
     or jsonb_array_length(v->'previous'->'podium') <> 3 then raise exception 'temporada nueva: %', v; end if;
end $test$;

-- Como jugador que no ganó nada: no ve ni consigue los marcos, y no toca la tabla.
grant execute on function pg_temp.j(integer) to authenticated;
select set_config('request.jwt.claim.sub', '5ea50000-0000-4000-a000-000000000012', true) \gset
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
    $$select public._close_pass('2027-01-01')$$,
    $$select public._grant_pass_level('5ea50000-0000-4000-a000-000000000012', '2027-02-01', 20)$$,
    $$select public.claim_pass_reward(1)$$,
    $$select public.claim_pass_reward(21)$$,
    $$select public.claim_pass_reward(null)$$,
    $$select public._season_view('5ea50000-0000-4000-a000-000000000001', '2027-01-01')$$
  ] loop
    v_paso := true;
    begin execute v_sql; exception when others then v_paso := false; end;
    if v_paso then raise exception 'se pudo: %', v_sql; end if;
  end loop;
  if (public.get_season_ranking()->>'number')::int <> 2 then raise exception 'get_season_ranking'; end if;
  if (public.get_my_season()->>'points')::int <> 0 then raise exception 'get_my_season sin puntos'; end if;
  if (select count(*) from public.get_player_badges(array['5ea50000-0000-4000-a000-000000000011','5ea50000-0000-4000-a000-000000000020','5ea50000-0000-4000-a000-000000000021']::uuid[])
       where tier = 1) <> 2 then raise exception 'insignias: el invitado no lleva rango, el resto sí'; end if;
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

-- ---------- Pase de batalla ----------
do $test$
declare v_id uuid; n integer;
begin
  -- Siete partidas en un día suman como cinco; más una misión y un desafío semanal.
  for n in 1..7 loop
    select id into v_id from public.games where player1_id = pg_temp.j(1) or player2_id = pg_temp.j(1) order by id offset n limit 1;
    insert into public.objective_game_events (game_id, profile_id, mode, won, processed_at)
    values (v_id, pg_temp.j(1), 'persona', false, '2027-02-03 15:00+00');
  end loop;
  perform pg_temp.es(public._pass_xp(pg_temp.j(1), '2027-02-01'), 50, 'experiencia con tope');
  insert into public.daily_mission_assignments (profile_id, local_date, template_slug, reward_amount_snapshot, completed_at)
  values (pg_temp.j(1), '2027-02-03', 'finish_1', 20, now()), (pg_temp.j(1), '2027-02-04', 'finish_1', 20, null),
         (pg_temp.j(1), '2027-01-31', 'finish_1', 20, now());
  perform pg_temp.es(public._pass_xp(pg_temp.j(1), '2027-02-01'), 80, 'experiencia con misión');
end $test$;

select coins as antes from public.profiles where id = '5ea50000-0000-4000-a000-000000000001' \gset
set local role authenticated;
select public.claim_pass_reward(1) is not null and public.claim_pass_reward(1) is not null as ok \gset
do $test$ begin
  begin perform public.claim_pass_reward(2); exception when others then return; end;
  raise exception 'reclamó un nivel al que no llegó';
end $test$;
reset role;
select coins - :antes = 50 as pagado_una_vez from public.profiles where id = '5ea50000-0000-4000-a000-000000000001' \gset
\if :pagado_una_vez
\else
  do $$ begin raise exception 'el nivel 1 no pagó 50 monedas exactamente una vez'; end $$;
\endif

do $test$
declare v_antes integer;
begin
  -- Cierre: entrega lo que faltaba y no repite lo reclamado.
  insert into public.daily_mission_assignments (profile_id, local_date, template_slug, reward_amount_snapshot, completed_at)
  select pg_temp.j(1), d::date, t, 20, now() from generate_series('2027-02-05'::date, '2027-02-15', '1 day') d,
         unnest(array['finish_1','finish_2','win_human_1']) t;
  select coins into v_antes from public.profiles where id = pg_temp.j(1);
  perform public._close_pass('2027-02-01');
  if exists (select 1 from public.pass_claims where level > 1) then raise exception 'cerró un mes en curso'; end if;
  create or replace function public._season_month(p_at timestamptz)
  returns date language sql stable set search_path = '' as $$select '2027-03-01'::date$$;
  perform public._close_pass('2027-02-01');
  perform public._close_pass('2027-02-01');
  perform pg_temp.es((select count(*)::int from public.pass_claims where profile_id = pg_temp.j(1)), 20, 'niveles entregados');
  -- Del 2 al 19 sin el 10: 100 + 150 + 15 de 25 = 625. Medalla y marco son nuevos: sin monedas.
  perform pg_temp.es((select coins from public.profiles where id = pg_temp.j(1)) - v_antes, 625, 'monedas del cierre');
  if not exists (select 1 from public.profile_frames where profile_id = pg_temp.j(1) and frame_slug = 'pase')
     or not exists (select 1 from public.profile_medals where profile_id = pg_temp.j(1) and medal_slug = 'pase') then
    raise exception 'faltan la medalla o el marco del pase'; end if;
end $test$;

-- La partida real: el cambio de estado dispara el registro.
do $test$
declare v_id uuid := gen_random_uuid();
begin
  insert into public.tables (id, name, creator_id, creator_username, opponent_id, opponent_username, bet, is_private, status)
  values (v_id, 'Real', pg_temp.j(7), 'a', pg_temp.j(8), 'b', 10, false, 'playing');
  insert into public.games (id, player1_id, player2_id, player1_username, player2_username, current_turn, mano_player, bet, status, played_cards)
  values (v_id, pg_temp.j(7), pg_temp.j(8), 'a', 'b', pg_temp.j(7), pg_temp.j(7), 20, 'playing', '[{}]');
  update public.games set status = 'finished', winner_id = pg_temp.j(7), player1_score = 15 where id = v_id;
  perform pg_temp.es(pg_temp.puntos(7, '2027-03-01'), 20, 'el final de la partida no anotó');
end $test$;

rollback;

\echo '✅ Temporadas y pase: todo bien.'
