# AGENTS.md

Behavioral guidelines to reduce common LLM coding mistakes. Merge with project-specific instructions as needed.

**Tradeoff:** These guidelines bias toward caution over speed. For trivial tasks, use judgment.

## 1. Think Before Coding

**Don't assume. Don't hide confusion. Surface tradeoffs.**

Before implementing:
- State your assumptions explicitly. If uncertain, ask.
- If multiple interpretations exist, present them - don't pick silently.
- If a simpler approach exists, say so. Push back when warranted.
- If something is unclear, stop. Name what's confusing. Ask.

## 2. Simplicity First

**Minimum code that solves the problem. Nothing speculative.**

- No features beyond what was asked.
- No abstractions for single-use code.
- No "flexibility" or "configurability" that wasn't requested.
- No error handling for impossible scenarios.
- If you write 200 lines and it could be 50, rewrite it.

Ask yourself: "Would a senior engineer say this is overcomplicated?" If yes, simplify.

## 3. Surgical Changes

**Touch only what you must. Clean up only your own mess.**

When editing existing code:
- Don't "improve" adjacent code, comments, or formatting.
- Don't refactor things that aren't broken.
- Match existing style, even if you'd do it differently.
- If you notice unrelated dead code, mention it - don't delete it.

When your changes create orphans:
- Remove imports/variables/functions that YOUR changes made unused.
- Don't remove pre-existing dead code unless asked.

The test: Every changed line should trace directly to the user's request.

## 4. Goal-Driven Execution

**Define success criteria. Loop until verified.**

Transform tasks into verifiable goals:
- "Add validation" → "Write tests for invalid inputs, then make them pass"
- "Fix the bug" → "Write a test that reproduces it, then make it pass"
- "Refactor X" → "Ensure tests pass before and after"

For multi-step tasks, state a brief plan:
```
1. [Step] → verify: [check]
2. [Step] → verify: [check]
3. [Step] → verify: [check]
```

Strong success criteria let you loop independently. Weak criteria ("make it work") require constant clarification.

---

**These guidelines are working if:** fewer unnecessary changes in diffs, fewer rewrites due to overcomplication, and clarifying questions come before implementation rather than after mistakes.

---

# Trucazo — reglas de la casa (específico de este proyecto)

Truco argentino online, a 15 o 30 puntos, sin flor, con monedas ficticias.
Dos modalidades: 1v1 (mano a mano) y 2vs2 (en parejas, cuatro jugadores).
Stack: Next.js 15 (App Router) + React + TypeScript + Tailwind + Supabase
(Auth + Postgres + Realtime + RPC `security definer`).

## Documentación y continuidad

- Leer primero `README.md`: presenta Trucazo y dice qué documento consultar según la tarea. Después leer el estado actual, el próximo paso y el último traspaso del tema; no cargar todos los manuales por rutina.
- Documentos principales: `docs/android.md` (app, etapas y Play; **en pausa**), `docs/juego.md` (Historia, 1v1, parejas, bots, torneos y chat de mesa), `docs/backend.md` (base, seguridad, configuración y pruebas), `docs/diseno.md` (sistema visual y recursos), `docs/producto.md` (misiones y propuestas), `docs/operacion.md` (soporte, cuentas, correos, SEO e incidentes), `docs/seguridad.md` (qué se protege, de quién y qué mirar al revisar).
- Cada dato tiene un lugar: actualizar decisiones, pruebas, pendientes y traspasos en el documento del tema y enlazar entre temas, sin duplicar capítulos. No crear un `.md` nuevo por sesión, propuesta o entrega.
- **«Estado actual» es una foto:** se reescribe entera, con fecha, cuando algo cambia. Lo que deja de ser cierto pasa a un capítulo fechado o se borra; nunca dejar dos versiones que se contradigan. En el README, cada tema tiene una sola línea en «En qué estamos» y cada sesión cambia sólo la suya.
- Anotar lo que no se ve en el código: reglas, trampas, decisiones del dueño y cómo se comprobó cada cosa (dónde y cuándo). La evidencia larga va en la descripción del PR. Antes de actuar sobre una nota vieja, comprobarla contra el código o con una consulta de sólo lectura.
- Escribir en castellano claro, con espacios entre palabras y números; no abreviar para ahorrar lugar.
- **Android está en pausa** desde el 07/11/2026, hasta que AdSense dé el okey (anuncios aprobados) y Trucazo genere ingresos. No trabajar etapas ANDROID-XX salvo pedido del dueño. Las reglas de esas sesiones están en [docs/android.md](docs/android.md#android-reglas-sesion).
  **Mientras dure la pausa, no hablarle al dueño de la app Android** (pedido del dueño, 11/11/2026): ni en las respuestas ni en los resúmenes. Lo técnico (versión nueva de la app sí/no, compatibilidad) va sólo en la descripción del PR. Mencionarla únicamente si un cambio rompería algo que hoy le importa o si él pregunta por Android.
- La fuente del sistema de diseño es `docs/diseno.md`; si cambia, actualizar su copia técnica `.design-sync/conventions.md`, que lee el generador.

## El dueño no programa
El dueño del proyecto **no escribe código**: define el qué y el por qué, no el cómo.
- Explicá en criollo, sin jerga. Si usás un término técnico, definilo o usá una analogía.
- Para cualquier cosa que él tenga que ejecutar (correr SQL, exportar, clicks en un
  panel): instrucciones paso a paso, "copiá y pegá esto acá". No asumas que sabe usar
  una terminal, git, o qué es una "migración" sin explicación.
- Confirmaciones simples y tranquilizadoras; no lo abrumes con detalle innecesario.

## El servidor es la única autoridad (la lógica vive en SQL, NO en el cliente)
- Toda la lógica del juego (jugar carta, envido, truco, repartir, puntajes, monedas)
  corre en funciones `security definer` de Postgres. El cliente
  (`src/app/game/[id]/GameClient.tsx`) es un "reflejo": llama RPCs y muestra lo que
  devuelven. No metas reglas de juego en el cliente.
- Las manos viven en `game_hands` (RLS por jugador, **fuera de Realtime**) para que no
  se filtren las cartas del rival. Nunca las pongas en la fila de `games`.
- `src/lib/truco.ts` solo tiene utilidades de presentación (ranking, imágenes). Su
  lógica está **espejada en SQL** (`_truco_deck`, `_envido_points`, etc.): si cambiás
  una, cambiá la otra.

## Backend: cómo se trabajan los cambios
- **No hay CI/CD ni deploy automático del backend.** El dueño corre cada migración a
  mano en el SQL Editor de Supabase.
- Para cambiar una función ya aplicada: **creá una migración NUEVA** en
  `supabase/migrations/` (con fecha posterior). **Nunca edites una migración ya
  aplicada** — Supabase las corre por orden alfabético de nombre, así que el orden
  importa (ojo con dos migraciones del mismo día que redefinen la misma función).
- `supabase/schema/` es la **foto** del estado actual del backend (tablas, funciones,
  RLS) para reconstruir de cero. `supabase/migrations/` es el historial incremental.
- Configuración que NO es SQL y se setea a mano en el panel: Realtime en `games`/
  `tables`, el trigger `handle_new_user`, el cron de `sweep_stale_games`, y la
  **región de las funciones de Vercel: `gru1` (São Paulo)**, que tiene que ser la
  misma que la de Supabase. Si no coinciden, cada consulta del servidor cruza el
  continente: medido, con las funciones en Washington el HTML del lobby tardaba
  3 segundos en llegar; con las dos en São Paulo, 523 ms.

## Comprobar y revisar
- **Antes de dar un cambio por terminado,** seguir la guía `verify` (`.claude/skills/verify/SKILL.md`): qué pruebas correr según lo que se tocó y cómo mirar la mesa.
- **Cambios delicados: revisión aparte antes de pedir el merge.** Son los que tocan `supabase/`, monedas, puntos o premios, cuentas y sesiones, permisos, datos personales, `src/app/api/` o cobros. Revisar la diferencia completa contra [docs/seguridad.md](docs/seguridad.md) (en Claude, `/code-review medium`), corregir lo que aparezca y anotar en la descripción del PR qué se revisó y qué se encontró. La revisión no aprueba ni mergea: eso lo decide el dueño.
- **El repositorio es público:** una falla de seguridad sin resolver se le cuenta al dueño por privado, nunca en un PR, un issue o un documento.

## Web y app Android: un solo servidor, dos pantallas
Guía completa y ejemplos: [Cómo llegan los cambios](docs/android.md#como-llegan-los-cambios).
- **Producción web = `master`.** Vercel publica solo cada merge a `master`. Nunca
  publicar producción desde otra rama ni con la CLI de Vercel; para probar, usar la
  preview del PR. (Hasta el 30/10/2026 la web salía de la rama Android: no repetirlo.)
- **Supabase y los servicios web que usa la app** (`src/app/api/android`, `community`,
  `account`, `uploads`, `analytics`) atienden a la vez a la web y a **todas las
  versiones de la app instaladas**, que se actualizan cuando cada persona quiere. Todo
  cambio debe seguir funcionando para la versión mínima admitida
  (`app_compatibility.policy.minimum_code`). Agregar en vez de renombrar o borrar:
  función nueva, parámetro opcional, campo nuevo en la respuesta.
- **Las pantallas de la app son las de `src/`**: `apps/mobile` las importa. Un cambio de
  pantalla web entra en el próximo APK; el workflow «Android Capacitor» lo verifica en
  cada PR que toca `src/`. Lo que es sólo de la app va por props opcionales que dejan
  la web igual.
- En cada PR, decir en la descripción si **necesita versión nueva de la app** (sí/no). Durante la pausa de Android, sólo en el PR, no en la conversación.

## Diseño y estética
Prioridad alta: todo pulido y simple de entender. UI limpia, sin texto denso.
- La partida debe entrar completa en una sola pantalla, sin deslizar. Adaptar
  mesa, cartas y avatares al alto disponible; nunca resolverlo cortando controles
  ni agregando scroll. Verificar también los cantos con más opciones.

## Velocidad (todo esto se midió en producción, no es teoría)
- **Nada de lo que se ve al abrir una pantalla puede entrar con `animate-fade-up`.**
  Arranca en opacidad 0, y Chrome descarta para siempre, como candidato a LCP,
  cualquier cosa que se haya pintado invisible. La métrica termina midiendo lo que
  aparece tarde: en la portada llegó a medir el botón "Instalar app". Arriba de
  todo, sin animación de entrada.
- Animaciones infinitas: sólo opacidad y `transform`. Animar `box-shadow` obliga al
  navegador a repintar en cada cuadro, para siempre; el resplandor del cofre se
  comía ~100 ms de hilo principal por segundo.
- Las imágenes se guardan a 3x su uso **más grande de todo el sitio**, no a la
  resolución que vino ni al tamaño de una sola pantalla.
- `next/image` marca `lazy` toda imagen que no diga `priority`. Lo que se ve al
  abrir (las cartas de la mano) va con `priority`, o el navegador ni la pide hasta
  después de calcular la pantalla.
- Las páginas de servidor le preguntan a la base **en paralelo** (`Promise.all`),
  nunca de a una: cada ida y vuelta se paga entera y el navegador no puede empezar
  nada hasta que llega el HTML.
