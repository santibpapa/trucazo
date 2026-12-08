import { NextResponse, type NextRequest } from 'next/server'
import { updateSession } from '@/lib/supabase/middleware'
import { preferredRepresentation } from '@/lib/accept'
import { PUBLIC_PATHS, markdownSlug } from '@/lib/routes'
import { checkApiCompatibility } from '@/lib/supabase/app-compatibility'

// Además de refrescar la sesión de Supabase, el middleware decide en qué formato
// servir las páginas públicas.
//
// Un agente de IA puede pedir la misma dirección con la cabecera
// "Accept: text/markdown" y recibir el texto sin la interfaz, en vez del HTML.
// Es la convención de acceptmarkdown.com. Las personas con navegador siguen
// recibiendo HTML exactamente igual que antes.

/** '/pardas-truco-reglas' → '/pardas-truco-reglas'; '/' → '' (como en routes.ts). */
function normalizarCamino(pathname: string): string {
  if (pathname === '/') return ''
  return pathname.endsWith('/') ? pathname.slice(0, -1) : pathname
}

export async function middleware(request: NextRequest) {
  if (request.nextUrl.pathname.startsWith('/api/')) {
    const incompatible = await checkApiCompatibility(request)
    if (incompatible) {
      if (request.headers.get('origin') === 'https://localhost') incompatible.headers.set('Access-Control-Allow-Origin', 'https://localhost')
      incompatible.headers.set('Cache-Control', 'no-store')
      return incompatible
    }
    // Cada servicio comprueba la sesión por su cuenta (y la renueva si venció),
    // así que acá no se repite: ahorra CPU de Vercel en cada llamada.
    return NextResponse.next()
  }
  const camino = normalizarCamino(request.nextUrl.pathname)
  const esContenidoPublico = PUBLIC_PATHS.includes(camino)

  // El resto del sitio (lobby, partidas, perfil, APIs) no cambia en nada.
  if (!esContenidoPublico) {
    return await updateSession(request)
  }

  const formato = preferredRepresentation(request.headers.get('accept'))

  // El cliente pidió explícitamente algo que no sabemos producir y no dejó
  // alternativa. Corresponde decirlo, no mandarle HTML como si nada.
  if (formato === null) {
    return new NextResponse(
      'No puedo servir esta página en el formato pedido. Disponibles: text/html, text/markdown.\n',
      {
        status: 406,
        headers: {
          'Content-Type': 'text/plain; charset=utf-8',
          Vary: 'Accept',
        },
      },
    )
  }

  if (formato === 'markdown') {
    const destino = request.nextUrl.clone()
    destino.pathname = `/_md/${markdownSlug(camino)}.md`

    const respuesta = NextResponse.rewrite(destino)
    respuesta.headers.set('Content-Type', 'text/markdown; charset=utf-8')
    respuesta.headers.set('Vary', 'Accept')
    return respuesta
  }

  // HTML, el caso de siempre: nada cambia respecto de antes.
  //
  // NOTA sobre el "Vary: Accept" en las respuestas HTML. Lo ideal sería que también
  // lo llevaran, para avisarle a las cachés intermedias que esta dirección puede
  // devolver dos formatos distintos. No se puede: Next 14 escribe su propia
  // cabecera Vary ("RSC, Next-Router-State-Tree, ...") DESPUÉS del middleware y pisa
  // cualquier valor que pongamos acá. Se probó desde el middleware y desde
  // next.config: en los dos casos gana Next.
  //
  // Se podría forzar desde la configuración de Vercel, pero eso reemplazaría la
  // cabecera de Next y rompería su cacheo interno de navegación. No compensa.
  //
  // En la práctica el riesgo es chico: este middleware decide el formato en CADA
  // pedido y antes de la caché, así que la versión HTML y la markdown viven en
  // direcciones internas distintas y no pueden mezclarse. La versión markdown sí
  // lleva su "Vary: Accept", que es donde más importa.
  return await updateSession(request)
}

// Dónde corre el middleware. Cada pasada gasta CPU de Vercel, que en el plan
// gratis es poca (4 h por mes): en noviembre de 2026 se llegó al 90% del cupo,
// casi todo en pedidos que no necesitan sesión. Por eso queda afuera:
// - cualquier archivo con extensión (manifest, sw.js, sonidos, fuentes, imágenes,
//   llms.txt, assetlinks.json, los .md para agentes, y los .php/.env de los bots);
// - lo interno de Next y Vercel, las imágenes para compartir, robots y sitemap;
// - los prefetch del navegador: Next pide por adelantado las páginas de los links.
//   Las privadas igual revisan la sesión por su cuenta y redirigen al login.
// - /api/analytics: llega una vez por cada pantalla abierta y no necesita nada
//   del middleware (no lleva control de versión ni sesión renovada acá).
// Siempre corre en el resto de /api (control de versión de la app Android) y en
// /, /login y /register, que mandan al lobby a quien ya entró aunque la página
// venga de un prefetch.
export const config = {
  matcher: [
    {
      source: '/((?!_next/|api/analytics(?:/|$)|_vercel/|_md/|og(?:/|$)|opengraph-image|robots\\.txt|sitemap\\.xml|\\.well-known/|.*\\.\\w+$).*)',
      missing: [
        { type: 'header', key: 'next-router-prefetch' },
        { type: 'header', key: 'purpose', value: 'prefetch' },
      ],
    },
    '/api/((?!analytics(?:/|$)).*)',
    '/',
    '/login',
    '/register',
  ],
}
