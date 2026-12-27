import { Avatar, Panel } from '@/components/ui'
import TierBadge from '@/components/TierBadge'
import { LOSS, seasonTimeLeft, TIERS, WIN, type SeasonPlayer, type SeasonRankingData } from '@/lib/season'
import RankBadge from './RankBadge'

// Rangos de diferencia con el rival: los dos extremos y el empate.
const EXAMPLES = [
  { rival: 'Mucho más alto que vos', diff: 4 },
  { rival: 'De tu mismo rango', diff: 0 },
  { rival: 'Mucho más bajo que vos', diff: -4 },
]

const PRIZES = [
  { place: '1.º', frame: 'temporada_campeon', name: 'Marco Campeón' },
  { place: '2.º y 3.º', frame: 'temporada_podio', name: 'Marco Podio' },
  { place: 'Top 10', emoji: '🏅', name: 'Medalla de temporada' },
]

export default function SeasonRanking({ season, owner }: { season: SeasonRankingData; owner: string }) {
  const month = new Date(`${season.month}T12:00:00Z`).toLocaleDateString('es-AR', { month: 'long', timeZone: 'UTC' })
  const outside = season.me && season.me.rank > season.players.length ? season.me : null
  const podium = season.previous?.podium

  return (
    <>
      <Panel className="flex flex-col gap-4 p-4">
        <div className="flex items-baseline justify-between gap-3">
          <h2 className="font-display text-lg font-extrabold text-cream">
            Temporada {season.number} <span className="font-semibold text-muted">· {month}</span>
          </h2>
          <span className="shrink-0 text-xs font-semibold text-gold" suppressHydrationWarning>{seasonTimeLeft(season.ends_at)}</span>
        </div>
        <ul className="grid grid-cols-3 gap-2 text-center">
          {PRIZES.map(prize => (
            <li key={prize.place} className="flex flex-col items-center gap-1.5">
              {prize.frame
                ? <Avatar name="★" size={44} frame={prize.frame} />
                : <span aria-hidden="true" className="flex h-11 items-center text-3xl leading-none">{prize.emoji}</span>}
              <span className="text-sm font-bold text-cream">{prize.place}</span>
              <span className="text-xs leading-tight text-muted">{prize.name}</span>
            </li>
          ))}
        </ul>
        <details className="border-t border-line pt-3 text-sm text-muted">
          <summary className="cursor-pointer font-semibold text-cream">Puntos y rangos</summary>
          <ul className="mt-2 flex list-disc flex-col gap-1 pl-5">
            <li>En los 1 contra 1 online, ganar suma y perder resta. Cuánto depende del rango de tu rival.</li>
            <li>Irte de la partida cuenta como perder.</li>
            <li>Contra el mismo rival cuentan las primeras 5 partidas del día. Los invitados cuentan como un solo rival.</li>
            <li>Si hay empate, va primero quien llegó antes. Historia y parejas no cuentan.</li>
          </ul>
          <table className="mt-3 w-full text-xs tabular">
            <thead>
              <tr className="text-subtle">
                <th className="pb-1 text-left font-semibold">Tu rival</th>
                <th className="pb-1 text-right font-semibold">Si ganás</th>
                <th className="pb-1 text-right font-semibold">Si perdés</th>
              </tr>
            </thead>
            <tbody>
              {EXAMPLES.map(({ rival, diff }) => (
                <tr key={rival}>
                  <td className="py-0.5">{rival}</td>
                  <td className="py-0.5 text-right font-semibold text-gold">+{WIN.base + WIN.step * diff}</td>
                  <td className="py-0.5 text-right font-semibold text-cream">−{LOSS.base - LOSS.step * diff}</td>
                </tr>
              ))}
            </tbody>
          </table>
          <ul className="mt-3 flex flex-col gap-1.5">
            {TIERS.map((tier, i) => (
              <li key={tier.name} className="flex items-center justify-between gap-3">
                <TierBadge tier={i + 1} />
                <span className="text-xs tabular">Desde {tier.from} puntos</span>
              </li>
            ))}
          </ul>
        </details>
      </Panel>

      {podium && (
        <p className="text-sm text-muted">
          Podio de la Temporada {season.previous!.number}:{' '}
          {podium.map((p, i) => (
            <span key={p.rank}>{i > 0 && ' · '}{p.rank}.º <strong className="text-cream">{p.username}</strong></span>
          ))}
        </p>
      )}

      {season.players.length === 0 ? (
        <Panel className="flex flex-col gap-1 border-dashed p-10 text-center">
          <p className="font-medium text-muted">Todavía no sumó nadie</p>
          <p className="text-sm text-subtle">Ganá una partida online y arrancás primero.</p>
        </Panel>
      ) : (
        <div className="flex flex-col gap-2">
          {season.players.map(p => <SeasonRow key={p.id} player={p} me={p.id === owner} />)}
        </div>
      )}

      {outside && (
        <div className="flex flex-col gap-2">
          <p className="text-xs uppercase tracking-widest text-subtle">Tu puesto</p>
          <SeasonRow player={outside} me />
        </div>
      )}
      {!season.me && season.players.length > 0 && (
        <p className="text-center text-sm text-muted">Todavía no sumaste puntos en esta temporada.</p>
      )}
    </>
  )
}

function SeasonRow({ player, me }: { player: SeasonPlayer; me?: boolean }) {
  return (
    <Panel className={`flex items-center gap-3 p-3 ${me ? 'border-gold shadow-gold-ring' : ''}`}>
      <RankBadge rank={player.rank} />
      <Avatar url={player.avatar_url} name={player.username} size={44} frame={player.active_frame} medal={player.medal} />
      <div className="min-w-0 flex-1">
        <p className="truncate text-sm font-semibold text-cream">
          {player.username}
          {me && <span className="ml-1 text-gold">(vos)</span>}
        </p>
        <p className="mt-1 flex flex-wrap items-center gap-x-2 gap-y-1 text-[11px] text-subtle">
          <TierBadge tier={player.tier} />
          {player.won} {player.won === 1 ? 'ganada' : 'ganadas'} de {player.played}
        </p>
      </div>
      <div className="shrink-0 text-right">
        <span className="block font-display text-xl font-extrabold leading-none text-gold tabular">{player.points}</span>
        <span className="text-[10px] uppercase tracking-wider text-subtle">{player.points === 1 ? 'punto' : 'puntos'}</span>
      </div>
    </Panel>
  )
}
