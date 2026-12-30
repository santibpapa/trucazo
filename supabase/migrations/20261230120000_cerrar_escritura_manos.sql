-- ============================================================
-- TRUCAZO — Nadie se cambia sus propias cartas
-- Fecha: 2026-12-30
--
-- En la base real esta puerta YA está cerrada (leído el 30/12/2026): correr esto
-- ahí no cambia nada. Sirve para las bases que se arman desde cero: dos
-- migraciones del 20/06 corren por orden alfabético y la segunda
-- (ocultar_cartas) volvía a abrir lo que la primera (lock_down) había cerrado.
--
-- Las cartas las mueven sólo las funciones del servidor. No depende de ninguna
-- otra migración pendiente y se puede correr más de una vez.
-- ============================================================

drop policy if exists "actualizar mi mano" on public.game_hands;
