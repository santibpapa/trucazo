import type { Metadata } from 'next'
import { privateMetadata } from '@/lib/seo'

export const metadata: Metadata = { title: 'Temporada', ...privateMetadata }

export default function RankingLayout({ children }: { children: React.ReactNode }) {
  return children
}
