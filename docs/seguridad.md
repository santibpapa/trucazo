# Seguridad: qué protegemos y de quién

Sirve para revisar cambios con criterio: ni dejar pasar lo importante ni frenar por riesgos que acá no existen. Escrito el 30/12/2026 leyendo el código. Los permisos de tablas y funciones se comprobaron además en una base de prueba reconstruida, y las políticas de las tablas del juego, en producción (consulta de sólo lectura).

**Este repositorio es público.** Una falla sin resolver no se escribe acá, ni en un PR, ni en un issue: se le cuenta al dueño por privado y se documenta cuando está cerrada.

## Qué protegemos, en orden

1. **Las cartas ocultas.** Si alguien ve la mano del rival, el juego no vale nada.
2. **Las cuentas y los datos personales:** correos, sesiones, fotos, comentarios de las reseñas y denuncias.
3. **El resultado de las partidas, las monedas, los puntos de temporada y los premios.** Las monedas son ficticias, pero de ellas depende que la competencia sea justa.
4. **El panel de administración y las llaves del servidor.**
5. **Que el sitio siga en línea.** El plan gratuito tiene cupos: un pedido de más por jugador puede apagar la web, como pasó el 09/12.

Hoy no hay cobros. Antes de vender el pase hay que sumar acá qué se protege del pago y cómo.

## De quién

| Quién | Qué puede intentar |
| --- | --- |
| Un jugador con sesión, también invitado | Llamar a las funciones del servidor a mano, sin la pantalla: jugar fuera de turno, declararse ganador, cobrar dos veces, leer partidas ajenas |
| Alguien sin cuenta | Averiguar correos, probar contraseñas, llenar formularios, gastar el cupo |
| Dos jugadores de acuerdo, o uno con varias cuentas | Regalarse partidas para subir en la temporada |
| Alguien que molesta | Insultos, nombres o fotos ofensivas |

## Reglas que no se rompen

- **El servidor decide.** El navegador nunca manda un resultado, un puntaje ni un monto que el servidor acepte sin recalcular.
- **Las manos viven aparte** (`game_hands`, `team_hands`), cada jugador lee sólo la suya y ninguna de las dos tablas viaja por Realtime. Tampoco se copian a `games` ni a los avisos de partida.
- **El navegador no escribe tablas del juego.** Todo pasa por funciones. Las tablas nuevas nacen con RLS activado y, si no hace falta, sin ninguna política.
- **Las funciones nacen cerradas.** Se abre a los jugadores sólo la que hace falta, con `grant execute` en su migración, y se suma a `seguridad_privilegios_funciones.sql`. Las `security definer` llevan `search_path` fijo.
- **Quién sos sale de la sesión** (`auth.uid()`), nunca de un dato que manda el navegador.
- **Las funciones de administración comprueban `is_admin` adentro.** Esconder el botón no alcanza.
- **Todo lo que da monedas, puntos o premios se puede repetir sin pagar dos veces,** también con dos pedidos al mismo tiempo.
- **La llave de servicio** (`SUPABASE_SERVICE_ROLE_KEY`) se usa sólo en rutas del servidor. Las tareas programadas entran con una clave propia.
- **Entrar con nombre de usuario** contesta siempre lo mismo si falla, para que no sirva para averiguar qué cuentas existen, y nunca devuelve el correo.
- **Los archivos** se suben sólo a la carpeta propia. Las capturas de las reseñas son privadas; las fotos de perfil, públicas.

## Límites conocidos y aceptados

- El freno de intentos al entrar con nombre de usuario vive en la memoria de cada servidor: es un techo barato. El límite de fondo lo pone Supabase Auth.
- No hay `Content-Security-Policy`: mal puesta rompe Supabase, Google o las métricas (`next.config.mjs`).
- Ponerse de acuerdo para subir en la temporada se acota, no se impide: contra el mismo rival cuentan cinco partidas por día.
- El filtro de groserías detecta palabras sueltas; el resto depende de denuncias y bloqueos.

<a id="base-de-prueba"></a>

## La base de prueba y la de producción

`scripts/rebuild-db.sh` corre las migraciones por orden alfabético, que no siempre es el orden en que se aplicaron. Así, hasta el 30/12/2026, toda base armada desde cero dejaba que un jugador cambiara sus propias cartas: `20260620_lock_down.sql` cerraba esa escritura y `20260620_ocultar_cartas.sql`, que corre después, la volvía a abrir. En producción estaba cerrada. Lo cierra `20261230120000_cerrar_escritura_manos.sql` y lo vigila `seguridad_pr1.sql`.

Al revisar permisos no alcanza con mirar la base de prueba: compararla con `pg_policies` de producción, con una consulta de sólo lectura.

## Qué no hace falta marcar en una revisión

- Que la clave pública de Supabase (`NEXT_PUBLIC_SUPABASE_ANON_KEY`) o la de Web3Forms estén a la vista: son públicas por diseño. Protegen las reglas de la base.
- Que cualquiera pueda leer el nombre, las monedas y las estadísticas de un perfil: es información del juego.
- Que `anon` y `authenticated` figuren con permiso de escritura sobre tablas: es lo normal en Supabase. Lo que frena es RLS; hay que mirar las políticas.
- Tablas internas con RLS y sin políticas: están cerradas a propósito.
- Riesgos que exigen tener ya la llave de servicio o el panel de Supabase.

## Si pasa algo

1. Avisarle al dueño por privado, con qué pasa y a quién afecta.
2. Cortar el daño con lo más chico posible: cerrar la función con `revoke execute` o apagar la opción. El SQL lo corre el dueño.
3. Si se filtró una llave, anularla y crear otra en el panel del servicio. Borrarla del archivo no alcanza.
4. Arreglar con una migración nueva y una prueba que falle sin el arreglo.
5. Recién con el agujero cerrado, documentarlo en [Operación](operacion.md).
