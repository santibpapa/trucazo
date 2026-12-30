---
name: verify
description: Comprobar un cambio en Trucazo antes de darlo por terminado. Dice qué pruebas correr según lo que se tocó, cómo armar la base de prueba y cómo ver la mesa en el navegador.
---

# Comprobar un cambio en Trucazo

Mientras trabajás, corré sólo lo que toca tu cambio. Al final, una vez, la fila completa de la tabla. GitHub corre todo en el PR: esto es para llegar ahí sin sorpresas.

## Preparar (una vez por sesión)

```bash
npm ci && npm ci --prefix apps/mobile && npm run build:offline-campaign
export NODE_OPTIONS="--import $PWD/.claude/skills/verify/navegador.mjs"  # sólo en la nube
```

La segunda línea hace que las pruebas de navegador usen el Chromium ya instalado. Sin ella fallan con «Executable doesn't exist»; no es un error del cambio.

## Qué correr

| Si tocaste… | Corré |
| --- | --- |
| Cualquier `.ts` o `.tsx` | `npx tsc --noEmit` y `npm run lint` |
| `supabase/` | `.claude/skills/verify/base.sh` (base nueva y todas las pruebas SQL, unos 20 segundos) |
| Una función que llama el cliente (RPC) | además, `npm run check:rpc-allowlist` |
| Reglas del truco en `src/lib/truco.ts` o su copia SQL | `npx tsx scripts/sim.ts` y `base.sh` |
| La mesa 1v1 | `node scripts/check-game-polling-browser.mjs`, `node scripts/check-envido-recovery.mjs`, `node scripts/check-envido-reveal-browser.mjs` |
| El chat de mesa | `npm run check:match-chat` y `npm run check:match-chat:browser` |
| Lobby, carga de cartas o velocidad | `npm run check:performance:browser` |
| Correos, torneos, analítica | `npm run check:emails`, `check:tournaments`, `check:analytics` |
| Páginas públicas o el sitemap | `npm run build` y después `npm run check:agentes` |

`base.sh` acepta archivos sueltos: `.claude/skills/verify/base.sh supabase/tests/temporadas.sql`. Arma su propio PostgreSQL y lo borra al terminar. Saltea `game_completion_presence.sql`, que necesita una extensión que sólo instala GitHub.

## Ver la mesa

Las pruebas de la mesa usan la pantalla real con un servidor simulado. Ésta guarda capturas de 360×640; abrilas y miralas:

```bash
ENVIDO_SCREENSHOTS=/tmp/mesa node scripts/check-envido-reveal-browser.mjs
```

Mirá que la partida entre completa sin deslizar, que ningún cartel tape cartas o botones y que los cantos con más opciones también entren.

La partida de punta a punta, con cuentas y base reales pero vacías, corre sólo en GitHub: «Vidas de Historia de punta a punta» e «Invitaciones de punta a punta». Para esos cambios, abrí el PR y esperá esas dos.

## Reglas

- Nunca contra producción. Para mirar algo en producción, sólo consultas de lectura.
- Un arreglo lleva una prueba que falle sin él. Comprobá que falla antes de darla por buena.
- Si una prueba falla y no tiene que ver con tu cambio, no la repitas hasta que pase: buscá la causa. Los repartos son al azar, así que una prueba SQL que juega cartas puede fallar una vez cada tanto; repetila muchas veces para verlo.
- La base de prueba puede diferir de producción. Un caso y cómo compararlas, en [docs/seguridad.md](../../../docs/seguridad.md#base-de-prueba).
- Al terminar, decí qué corriste, qué pasó y qué quedó sin comprobar.
