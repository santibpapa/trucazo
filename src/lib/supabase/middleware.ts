import { createServerClient } from '@supabase/ssr'
import { NextResponse, type NextRequest } from 'next/server'
import { invitationPath } from '@/lib/table-invites'
import { authDestination } from '@/lib/auth-links'

export async function updateSession(request: NextRequest) {
  // Red de seguridad para el login con Google (OAuth): a veces Supabase nos
  // devuelve el ?code=… a la raíz del sitio (Site URL) en vez de a la página de
  // vuelta. Si vemos un código en cualquier página que no sea /auth/callback,
  // lo reenviamos ahí para completar el login del lado del servidor.
  const oauthCode = request.nextUrl.searchParams.get('code')
  if (oauthCode && !['/auth/callback', '/auth/mobile', '/recuperar-cuenta'].includes(request.nextUrl.pathname)) {
    const url = request.nextUrl.clone()
    url.pathname = '/auth/callback'
    return NextResponse.redirect(url)
  }

  const pathname = request.nextUrl.pathname
  const privatePaths = [
    '/admin',
    '/lobby',
    '/game',
    '/profile',
    '/ranking',
    '/pase',
    '/tienda',
    '/comunidad',
    '/historia',
    '/torneos',
  ]
  // Solo la entrada dinámica. Los archivos públicos de la prueba local deben
  // poder descargarse sin cookies y abrirse sin renovar sesión por red.
  const isAndroidEntry = pathname === '/android'
  const isPrivate = isAndroidEntry || privatePaths.some(path =>
    pathname === path || pathname.startsWith(`${path}/`),
  )
  const isApi = pathname.startsWith('/api/') || pathname === '/auth/callback'
  const hasSupabaseSessionCookie = request.cookies
    .getAll()
    .some(({ name }) => name.startsWith('sb-') && name.includes('auth-token'))
  const mayRedirectAuthenticatedUser = ['/', '/login', '/register'].includes(pathname)
  const isInvitation = pathname.startsWith('/invitar/')

  // Una visita nueva a contenido público no necesita tocar Supabase. Esto mantiene
  // rápidas e independientes las landings, guías, imágenes OG, sitemap y robots.
  // Si existe una cookie o la ruta es privada/API, sí refrescamos y validamos sesión.
  if (!isPrivate && !isApi && !((mayRedirectAuthenticatedUser || isInvitation) && hasSupabaseSessionCookie)) {
    return NextResponse.next({ request })
  }

  let supabaseResponse = NextResponse.next({ request })

  const supabase = createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      cookies: {
        getAll() {
          return request.cookies.getAll()
        },
        setAll(cookiesToSet) {
          cookiesToSet.forEach(({ name, value }) =>
            request.cookies.set(name, value)
          )
          supabaseResponse = NextResponse.next({ request })
          cookiesToSet.forEach(({ name, value, options }) =>
            supabaseResponse.cookies.set(name, value, options)
          )
        },
      },
    }
  )

  // getClaims comprueba la firma de la sesión acá mismo, con la llave pública
  // del proyecto (se guarda 10 minutos). getUser le preguntaba al servidor de
  // Auth en cada página y en cada API: una ida y vuelta más antes de que la
  // página pudiera empezar, que en el 1% más lento pasaba de 1,9 segundos.
  // La página y la base siguen validando la sesión como siempre.
  const { data } = await supabase.auth.getClaims()
  const user = data?.claims ?? null

  if (isAndroidEntry && (!user || user.is_anonymous)) {
    const url = request.nextUrl.clone()
    url.pathname = '/login'
    url.searchParams.set('android', '1')
    return NextResponse.redirect(url)
  }

  if (!user && isPrivate) {
    const url = request.nextUrl.clone()
    url.pathname = '/login'
    const response = NextResponse.redirect(url)
    const next = authDestination(pathname)
    if (next) response.cookies.set('trucazo_auth_next', next, { path: '/', maxAge: 600, sameSite: 'lax', secure: request.nextUrl.protocol === 'https:' })
    return response
  }

  // Con sesión de cuenta real, la home, /login y /register redirigen al lobby
  // (no hace falta volver a entrar; si no, la home muestra botones de login a
  // alguien que ya entró). Los INVITADOS (sesión anónima) sí pueden pasar: si
  // tocan "Iniciar sesión" es porque quieren entrar con su cuenta de verdad, y
  // al hacerlo la sesión de invitado se reemplaza.
  if (user && !user.is_anonymous && mayRedirectAuthenticatedUser) {
    const url = request.nextUrl.clone()
    const invitation = invitationPath(url.searchParams.get('next'))
    url.pathname = invitation ?? '/lobby'
    if (invitation) url.search = ''
    return NextResponse.redirect(url)
  }

  return supabaseResponse
}
