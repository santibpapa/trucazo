import type { SupabaseClient } from '@supabase/supabase-js'
import type { SeasonRankingData } from './season'
import type { Accessory, Frame, GameHistory, Profile, Salon } from './types'

// Las mismas consultas para web y app; RLS y las RPC conservan la autoridad.
export async function loadProfile(client: SupabaseClient, owner: string) {
  const [profile, history, medals] = await Promise.all([
    client.from('profiles').select('*').eq('id', owner).single(),
    client.from('game_history').select('*').eq('player_id', owner).order('created_at', { ascending: false }).limit(20),
    client.rpc('player_medals', { p_uid: owner }),
  ])
  for (const result of [profile, history, medals]) if (result.error) throw result.error
  return { profile: profile.data as Profile, history: (history.data ?? []) as GameHistory[], earnedMedals: (medals.data ?? []) as string[] }
}

export async function loadRanking(client: SupabaseClient) {
  const { data, error } = await client.rpc('get_season_ranking')
  // PGRST202: la migración todavía no se aplicó. Se muestra como «no empezó».
  if (error && error.code !== 'PGRST202') throw error
  return { season: (data ?? null) as SeasonRankingData | null }
}

export async function loadShop(client: SupabaseClient, owner: string) {
  const [profile, salons, ownedSalons, frames, ownedFrames, accessories, ownedAccessories] = await Promise.all([
    client.from('profiles').select('coins,active_salon,active_frame,active_accessory,avatar_url,username').eq('id', owner).single(),
    client.from('salons').select('*').order('sort_order'),
    client.from('profile_salons').select('salon_slug').eq('profile_id', owner),
    client.from('frames').select('*').order('sort_order'),
    client.from('profile_frames').select('frame_slug').eq('profile_id', owner),
    client.from('accessories').select('*').order('sort_order'),
    client.from('profile_accessories').select('accessory_slug').eq('profile_id', owner),
  ])
  for (const result of [profile, salons, ownedSalons, frames, ownedFrames, accessories, ownedAccessories]) if (result.error) throw result.error
  const p = profile.data!
  return { initialCoins: p.coins as number, initialActiveSalon: p.active_salon ?? 'clasico',
    salons: (salons.data ?? []) as Salon[], initialOwnedSalons: (ownedSalons.data ?? []).map(o => o.salon_slug as string),
    initialActiveFrame: p.active_frame ?? 'ninguno', frames: (frames.data ?? []) as Frame[],
    initialOwnedFrames: (ownedFrames.data ?? []).map(o => o.frame_slug as string),
    initialActiveAccessory: p.active_accessory ?? 'ninguno', accessories: (accessories.data ?? []) as Accessory[],
    initialOwnedAccessories: (ownedAccessories.data ?? []).map(o => o.accessory_slug as string),
    avatarUrl: p.avatar_url ?? null, username: p.username as string }
}
