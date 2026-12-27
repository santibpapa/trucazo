// Temporadas: lo que devuelven get_season_ranking y get_my_season. Los puntos,
// los topes y los premios los decide el servidor (migración 20261227120000).

export interface SeasonPlayer {
  id: string
  username: string
  avatar_url: string | null
  active_frame: string | null
  medal: string
  rank: number
  points: number
  won: number
  played: number
}

export interface SeasonRankingData {
  number: number
  /** Primer día del mes, 'AAAA-MM-DD'. */
  month: string
  ends_at: string
  players: SeasonPlayer[]
  me: SeasonPlayer | null
  previous: { number: number; podium: { rank: number; username: string }[] | null } | null
}

export interface MySeason {
  number: number
  ends_at: string
  rank: number | null
  points: number
}

/** 'Termina hoy' o 'Faltan N días', contando días enteros que quedan. */
export function seasonTimeLeft(endsAt: string, now = Date.now()): string {
  const days = Math.floor((Date.parse(endsAt) - now) / 86_400_000)
  if (days < 1) return 'Termina hoy'
  return days === 1 ? 'Falta 1 día' : `Faltan ${days} días`
}
