/** @type {import('next').NextConfig} */

// Cabeceras de seguridad que se aplican a todas las páginas. Son señales de
// seguridad que Google valora y que protegen a los jugadores (evitan que el
// sitio se meta en un iframe ajeno, que el navegador adivine tipos de archivo,
// que se filtre la dirección de dónde venís, etc.).
// No incluimos Content-Security-Policy a propósito: mal configurada rompería
// Supabase, Google Login o las métricas de Vercel. Se puede sumar más adelante
// con cuidado.
const securityHeaders = [
  { key: 'X-Content-Type-Options', value: 'nosniff' },
  { key: 'X-Frame-Options', value: 'SAMEORIGIN' },
  { key: 'Referrer-Policy', value: 'strict-origin-when-cross-origin' },
  {
    key: 'Strict-Transport-Security',
    value: 'max-age=63072000; includeSubDomains; preload',
  },
  { key: 'X-DNS-Prefetch-Control', value: 'on' },
  {
    key: 'Permissions-Policy',
    value: 'camera=(), microphone=(), geolocation=()',
  },
]

const nextConfig = {
  // Permite verificar Android sin reemplazar el build que ya usa el servidor QA.
  distDir: process.env.TRUCAZO_NEXT_DIST_DIR || '.next',
  async headers() {
    return [
      { source: '/:path*', headers: securityHeaders },
      { source: '/sw.js', headers: [{ key: 'Cache-Control', value: 'no-cache' }] },
      { source: '/offline.html', headers: [{ key: 'Cache-Control', value: 'no-cache' }] },
      // Arte y sonidos públicos con nombres estables: reutilizarlos sin guardar
      // datos del juego. Sin esta cabecera el navegador vuelve a preguntar por cada
      // archivo en cada visita, y Vercel cuenta cada pregunta en su cupo de pedidos.
      // /lobby y /historia también son pantallas privadas: `:path+` exige algo
      // después de la barra, así la pantalla misma nunca se guarda.
      ...['/cartas/:path*', '/mesa/:path*', '/personajes/:path*', '/sounds/:path*', '/accesorios/:path*',
        '/objetivos/:path+', '/lobby/:path+', '/historia/:path+'].map(source => ({
        source,
        headers: [{ key: 'Cache-Control', value: 'public, max-age=86400, stale-while-revalidate=604800' }],
      })),
      { source: '/auth/mobile', headers: [{ key: 'Cache-Control', value: 'private, no-store' }, { key: 'Referrer-Policy', value: 'no-referrer' }, { key: 'X-Robots-Tag', value: 'noindex' }] },
      { source: '/recuperar-cuenta', headers: [{ key: 'Cache-Control', value: 'private, no-store' }, { key: 'Referrer-Policy', value: 'no-referrer' }, { key: 'X-Robots-Tag', value: 'noindex' }] },
    ]
  },
  // La página de Objetivos se dio de baja: todo vive en la ventana del cofre
  // del lobby. Quien tenga el link guardado cae en el lobby.
  //
  // /jugar-al-truco-online-gratis se dio de baja porque le competía a la portada:
  // decían lo mismo con distinto nombre y Google nunca llegó a indexarla (dos
  // meses online, cero impresiones). Redirigirla le pasa a la portada lo que
  // haya juntado en vez de dividir la señal entre las dos.
  async redirects() {
    return [
      { source: '/objetivos', destination: '/lobby', permanent: true },
      { source: '/jugar-al-truco-online-gratis', destination: '/', permanent: true },
    ]
  },
}

export default nextConfig
