import Link from 'next/link'
import { Panel } from '@/components/ui'
import type { loadRanking } from '@/lib/player-data'
import SeasonRanking from './SeasonRanking'

export default function RankingScreen({ season, owner }: Awaited<ReturnType<typeof loadRanking>> & { owner: string }) {
  return (
    <main className="min-h-screen w-full max-w-2xl mx-auto flex flex-col gap-5 px-4 sm:px-6 py-5 pb-24">
      {/* Encabezado */}
      <header className="flex items-center justify-between gap-3">
        <Link
          href="/lobby"
          className="inline-flex items-center gap-1.5 text-sm font-medium text-muted hover:text-gold transition-colors"
        >
          <BackIcon /> Lobby
        </Link>
        <h1 className="font-display text-2xl font-extrabold text-cream">Temporada</h1>
        <span className="w-12" aria-hidden="true" />
      </header>

      {season ? <SeasonRanking season={season} owner={owner} /> : (
        <Panel className="flex flex-col gap-1 border-dashed p-10 text-center">
          <p className="font-medium text-muted">La Temporada 1 empieza en enero</p>
          <p className="text-sm text-subtle">Un ranking nuevo cada mes, con premios para los mejores.</p>
        </Panel>
      )}
    </main>
  )
}

function BackIcon() {
  return (
    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
      <path d="M15 18l-6-6 6-6" />
    </svg>
  )
}
