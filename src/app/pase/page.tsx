import type { Metadata } from 'next'
import { redirect } from 'next/navigation'
import { privateMetadata } from '@/lib/seo'
import { createClient } from '@/lib/supabase/server'
import type { PassData } from '@/lib/season'
import PaseScreen from './PaseScreen'

export const metadata: Metadata = { title: 'Pase de batalla', ...privateMetadata }

export default async function PasePage() {
  const client = await createClient()
  const { data: { user } } = await client.auth.getUser()
  if (!user) redirect('/login')
  const { data, error } = await client.rpc('get_my_pass')
  // PGRST202: la migración todavía no se aplicó. Se muestra como «no empezó».
  if (error && error.code !== 'PGRST202') throw error
  return <PaseScreen initial={(data ?? null) as PassData | null} isGuest={user.is_anonymous === true} />
}
