// Temporadas y pase: lo que devuelven las RPC. Los puntos, los rangos y los
// premios los decide el servidor (migraciones 20261227120000 y 20261227130000).
// TIERS espeja _season_tier, y WIN y LOSS la cuenta de _record_season_game: si
// cambiás una, cambiá la otra.

export interface Tier {
  name: string
  from: number
  color: string
}

export const TIERS: Tier[] = [
  { name: 'Baraja', from: 0, color: '#b9a99a' },
  { name: 'Envido', from: 60, color: '#d99a5b' },
  { name: 'Truco', from: 200, color: '#c3ccd8' },
  { name: 'Retruco', from: 400, color: '#E8CF84' },
  { name: 'Vale Cuatro', from: 700, color: '#ff8a5c' },
]

/** Puntos contra un rival del mismo rango y lo que cambian por cada rango de diferencia. */
export const WIN = { base: 20, step: 4 }
export const LOSS = { base: 14, step: 3 }

export interface SeasonPlayer {
  id: string
  username: string
  avatar_url: string | null
  active_frame: string | null
  medal: string
  rank: number
  /** De 1 a 5: posición en TIERS. */
  tier: number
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
  tier: number
  points: number
}

/** Rango y racha de quien abrió una mesa. tier null: invitado o sin temporada. */
export interface PlayerBadge {
  id: string
  tier: number | null
  streak: number
}

export interface PassReward {
  track: 'free' | 'premium'
  level: number
  kind: 'coins' | 'medal' | 'frame' | 'accessory' | 'salon' | 'phrases'
  slug: string | null
  label: string
  coins: number
}

export interface PassData {
  number: number
  ends_at: string
  xp: number
  level: number
  xp_per_level: number
  coins: number
  claimed: number[]
  rewards: PassReward[]
}

/** 'Termina hoy' o 'Faltan N días', contando días enteros que quedan. */
export function seasonTimeLeft(endsAt: string, now = Date.now()): string {
  const days = Math.floor((Date.parse(endsAt) - now) / 86_400_000)
  if (days < 1) return 'Termina hoy'
  return days === 1 ? 'Falta 1 día' : `Faltan ${days} días`
}

/** Intensidad del fuego: 0 sin racha, 1 desde 3 seguidas, 2 desde 5, 3 desde 10. */
export function streakLevel(wins: number): 0 | 1 | 2 | 3 {
  return wins >= 10 ? 3 : wins >= 5 ? 2 : wins >= 3 ? 1 : 0
}
