# Trucazo

Truco argentino online a **15 o 30 puntos, sin flor y con monedas ficticias**. Incluye mano a mano, parejas, Historia y torneos. La web usa Next.js 15, React, TypeScript, Tailwind y Supabase; la app Android (en pausa) usa Capacitor y comparte las cuentas y el juego online.

[Abrir Trucazo](https://www.trucazo.com.ar)

<a id="estado-actual"></a>

## En qué estamos — 30/12/2026

Una línea por tema. Cada sesión reemplaza **sólo la línea de su tema**, con fecha; el detalle va en el documento del tema.

- **Web:** [www.trucazo.com.ar](https://www.trucazo.com.ar). **Caída desde el 09/12 y sigue caída al 27/12:** Vercel la pausó por agotar el cupo gratis de procesador. El recorte de consumo ya está en `master` ([PR #209](https://github.com/santibpapa/trucazo/pull/209), 30/12) y se publica cuando Vercel levante la pausa; Supabase sigue sano ([incidente](docs/operacion.md#web-caida-2026-12-09)). Lo publicado es siempre `master`: Vercel publica solo cada merge. — 30/12
- **Juego:** Historia (15 provincias, 66 rivales), 1v1, parejas y torneos terminados; hoy no se puede jugar porque la web está caída. Temporadas, rachas y pase de batalla gratis integrados y aplicados en la base el 30/12 ([PR #210](https://github.com/santibpapa/trucazo/pull/210)); se ven cuando vuelva la web. Vidas de Historia apagadas a propósito hasta poder cambiarlas por anuncios (decisión del dueño, 24/11). [Juego](docs/juego.md#estado-actual) — 30/12
- **Anuncios:** AdSense rechazó el sitio por «contenido de poco valor» (04/11). Se suma una guía nueva por semana (confirmado el 24/11); el glosario (13/11) y la de manos explicadas (24/11) están publicados. Google Ad Manager también rechazó la cuenta: todo lo de anuncios en pausa hasta sumarle valor al sitio. [Diagnóstico y guías](docs/juego.md#adsense-rechazo-poco-valor) — 29/11
- **App Android:** **en pausa** hasta que AdSense dé el okey (anuncios aprobados) y Trucazo genere ingresos. Etapas 1 a 17 cerradas, 18 empezada, nada publicado en Play. [Android](docs/android.md#android-estado-actual) — 08/11
- **Servidor:** un solo servidor para la web y la app: todo cambio en Supabase o en los servicios web tiene que seguir funcionando para las apps ya instaladas. [Cómo llegan los cambios](docs/android.md#como-llegan-los-cambios) — 07/11
- **Operación:** plan gratuito de Supabase y Vercel. Supabase figura sano al 27/12; cómo cerró su cuota de transferencia (egress) el 21/12 sólo se ve en su panel. SEO: el informe del 02/12 mostró más visitas desde Google. Reseñas: tablero #118 y Admin → Reseñas. Correos de novedades sin autorización para enviar (confirmado el 24/11); los recordatorios automáticos a quien dejó de jugar están activos. [Operación](docs/operacion.md#estado-actual) — 27/12

**Pendientes del dueño, fuera del código:** al 30/12, volver a poner la web en línea en Vercel (esperar el cupo o pasar a un plan pago) y confirmar que publique el último `master`; mirar en Supabase → Usage → Egress cómo cerró el ciclo que terminó el 21/12.

<a id="indice"></a>

## Qué leer según la tarea

| Si vas a trabajar en… | Leé primero | Consultá además cuando corresponda |
| --- | --- | --- |
| App Android (en pausa), etapas, Historia sin internet o Google Play | [Android](docs/android.md) | Juego, Backend y Diseño si la etapa los afecta. |
| Historia, 1v1, parejas, bots, torneos o chat de mesa | [Juego](docs/juego.md) | Backend para reglas SQL; Diseño para la presentación. |
| Base de datos, seguridad, configuración o pruebas SQL | [Backend](docs/backend.md) | El contrato y la evidencia del tema afectado. |
| Permisos, cuentas, monedas o revisar un cambio delicado | [Seguridad](docs/seguridad.md) | Backend para las pruebas de permisos. |
| Pantallas, mesa, cartas, recursos o velocidad visual | [Diseño](docs/diseno.md) | Android para la aceptación instalada. |
| Misiones, temporadas, rivalidades o grupos | [Producto](docs/producto.md) | Operación para publicar; Juego y Backend para implementar. |
| Soporte, cuentas, correos, SEO o incidentes de producción | [Operación](docs/operacion.md) | Backend para preparar y comprobar una corrección. |

**Para retomar:** leer [AGENTS.md](AGENTS.md), este README y el estado actual, próximo paso y último traspaso del tema correspondiente. Los documentos conservan su historial fechado; las entregas posteriores prevalecen sobre pendientes antiguos. No hace falta leer todos los manuales para una tarea.

## Ejecutar la web localmente

Estos pasos son para preparar el proyecto en una computadora. Node.js **24.22.1 o posterior de la rama 24** y un proyecto Supabase configurado; las herramientas adicionales de Android se explican en su documento.

1. Abrí una terminal dentro de la carpeta del proyecto e instalá las dependencias:

   ```bash
   npm ci
   ```

2. Creá un archivo llamado `.env.local` en esa carpeta y completá estos valores con la configuración pública del proyecto Supabase:

   ```dotenv
   NEXT_PUBLIC_SUPABASE_URL=https://<tu-proyecto>.supabase.co
   NEXT_PUBLIC_SUPABASE_ANON_KEY=<tu-anon-key>
   ```

   La configuración completa de base, servicios y variables opcionales está en [Backend](docs/backend.md#configuracion-base). Las claves privadas se guardan fuera de Git.

3. Iniciá la web:

   ```bash
   npm run dev
   ```

4. Abrí [localhost:3000](http://localhost:3000) en el navegador.

Comprobaciones habituales: `npm run lint`, `npx tsc --noEmit` y `npm run build`. Las pruebas SQL y su reconstrucción usan una base aislada; seguir [la receta de Backend](docs/backend.md#reconstruir-base).

## Reglas esenciales

- El servidor decide las reglas online, puntajes y monedas. Las manos son privadas y quedan fuera de Realtime.
- Una función SQL aplicada se corrige mediante una migración nueva. El dueño aplica el backend manualmente; no hay despliegue automático de SQL.
- Web y Android comparten el diseño. La partida debe entrar completa en una pantalla, con todos sus controles.
- Para modificar código, respetar las instrucciones de [AGENTS.md](AGENTS.md). [CLAUDE.md](CLAUDE.md) las importa tal cual para Claude: editar siempre AGENTS.md.
- Producción web = `master`, y todo cambio de servidor debe servirle también a la app instalada: ver [Cómo llegan los cambios](docs/android.md#como-llegan-los-cambios).

<a id="mantener-documentacion"></a>

## Mantener la documentación

Estos documentos son la memoria del proyecto: lo que una sesión nueva sabe al empezar. Sirven si son cortos, ciertos y fáciles de encontrar.

- **Un documento principal por tema.** Ahí van estado, decisiones, pruebas, pendientes y traspasos. No crear un archivo por sesión o entrega ni copiar capítulos entre documentos: enlazar.
- **«Estado actual» es una foto, no un diario.** Se reescribe entera cuando algo cambia, con la fecha de la revisión. Lo que deja de ser cierto pasa a un capítulo fechado o se borra.
- **En este README, cada tema tiene una sola línea** en «En qué estamos». Cada sesión cambia sólo la de su tema.
- **Anotar lo que no se ve en el código:** reglas, trampas, decisiones del dueño y cómo se comprobó cada cosa. La evidencia larga (hashes, tiempos, registros) va en la descripción del PR; el documento la enlaza.
- **Separar lo comprobado de lo supuesto.** Decir dónde y cuándo se comprobó (navegador, emulador, producción…). Una nota vieja no vale más que una consulta de sólo lectura a la realidad.
- **Escribir en castellano claro**, con espacios entre palabras y números. Nada de abreviar para ahorrar lugar.
- **Ordenado semanal:** una tarea programada revisa cada semana que los «Estado actual» coincidan con lo que realmente está en `master` y en producción, y propone las correcciones en un PR.

Si cambian las convenciones de [Diseño](docs/diseno.md#convenciones-diseno), actualizar también [.design-sync/conventions.md](.design-sync/conventions.md), que lee el generador. `public/_md/` se genera desde las páginas públicas. El historial completo de cualquier documento está en Git: un capítulo que se saca de un documento se enlaza a su versión anterior en GitHub.
