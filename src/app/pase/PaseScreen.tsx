'use client'

import { useEffect, useRef, useState } from 'react'
import Link from 'next/link'
import { Alert, Avatar, Button, Coins, CoinIcon, Panel, buttonClass } from '@/components/ui'
import { cn } from '@/components/ui/cn'
import { createClient } from '@/lib/supabase/client'
import { seasonTimeLeft, type PassData, type PassReward } from '@/lib/season'

const LEVELS = Array.from({ length: 20 }, (_, i) => i + 1)

export default function PaseScreen({ initial, isGuest }: { initial: PassData | null; isGuest: boolean }) {
  const [pass, setPass] = useState(initial)
  const [claiming, setClaiming] = useState<number | null>(null)
  const [error, setError] = useState('')
  const track = useRef<HTMLDivElement>(null)
  const startLevel = initial ? Math.max(initial.level, 1) : 1

  // Abre el camino en el nivel propio, sin mover el resto de la pantalla.
  useEffect(() => {
    const box = track.current
    const cell = box?.querySelector<HTMLElement>(`[data-level="${startLevel}"]`)
    if (box && cell) box.scrollLeft = cell.offsetLeft - (box.clientWidth - cell.clientWidth) / 2
  }, [startLevel])

  async function claim(level: number) {
    if (claiming) return
    setClaiming(level)
    setError('')
    const { data, error: failed } = await createClient().rpc('claim_pass_reward', { p_level: level })
    if (failed || !data) setError('No pudimos entregarte el premio. Reintentá en un momento.')
    else setPass(data as PassData)
    setClaiming(null)
  }

  return (
    <main className="mx-auto flex min-h-screen w-full max-w-4xl flex-col gap-5 py-5 pb-24">
      <header className="flex items-center justify-between gap-3 px-4 sm:px-6">
        <Link href="/lobby" className="inline-flex min-h-11 items-center text-sm font-medium text-muted hover:text-gold">‹ Lobby</Link>
        <h1 className="font-display text-xl font-extrabold text-cream sm:text-2xl">Pase de batalla</h1>
        {pass ? <Coins amount={pass.coins} size="sm" /> : <span className="w-12" aria-hidden="true" />}
      </header>

      {!pass ? (
        <div className="px-4 sm:px-6">
          <Panel className="flex flex-col items-center gap-4 border-dashed p-8 text-center">
            <p className="text-muted">{isGuest ? 'Registrate para subir de nivel y ganar premios.' : 'El pase empieza en enero, con la Temporada 1.'}</p>
            {isGuest && <Link href="/register" className={buttonClass('primary', 'md')}>Registrarme</Link>}
          </Panel>
        </div>
      ) : (
        <>
          <div className="px-4 sm:px-6">
            <Panel className="flex items-center gap-4 p-4">
              <span className="flex h-14 w-14 shrink-0 flex-col items-center justify-center rounded-2xl bg-gold text-ink">
                <span className="text-[9px] font-bold uppercase leading-none">Nivel</span>
                <span className="font-display text-2xl font-extrabold leading-none tabular">{pass.level}</span>
              </span>
              <div className="min-w-0 flex-1">
                <div className="flex items-baseline justify-between gap-2">
                  <p className="whitespace-nowrap font-semibold text-cream">Temporada {pass.number}</p>
                  <p className="whitespace-nowrap text-xs font-semibold text-gold" suppressHydrationWarning>{seasonTimeLeft(pass.ends_at)}</p>
                </div>
                <div className="mt-2 h-2 overflow-hidden rounded-full bg-base" aria-hidden="true">
                  <div className="h-full rounded-full bg-gold" style={{ width: `${pass.level >= 20 ? 100 : (pass.xp % pass.xp_per_level) / pass.xp_per_level * 100}%` }} />
                </div>
                <p className="mt-1.5 text-xs text-muted">
                  {pass.level >= 20 ? '¡Completaste el pase!' : `Te faltan ${pass.xp_per_level - pass.xp % pass.xp_per_level} de experiencia para el nivel ${pass.level + 1}`}
                </p>
              </div>
            </Panel>
          </div>

          {error && <div className="px-4 sm:px-6"><Alert>{error}</Alert></div>}

          <section aria-label="Premios por nivel" className="relative">
            <div ref={track} tabIndex={0} className="relative snap-x overflow-x-auto overscroll-x-contain px-4 pb-3 sm:px-6">
              <ol className="flex w-max gap-2">
                {LEVELS.map(level => {
                  const reached = level <= pass.level
                  const claimed = pass.claimed.includes(level)
                  const free = pass.rewards.find(r => r.level === level && r.track === 'free')
                  const premium = pass.rewards.find(r => r.level === level && r.track === 'premium')
                  return (
                    <li key={level} data-level={level} className="flex w-[104px] snap-center flex-col gap-2">
                      <div className={cn('flex h-[148px] flex-col items-center justify-between rounded-2xl border p-2.5 text-center',
                        reached && !claimed ? 'border-gold bg-gold-soft/40 shadow-gold-ring' : 'border-line bg-surface', !reached && 'opacity-60')}>
                        <span className="text-[10px] font-bold uppercase tracking-wider text-subtle">Gratis</span>
                        {free && <Reward reward={free} />}
                        {claimed ? <span className="flex h-9 items-center text-xs font-bold text-gold">✓ Tuyo</span>
                          : reached ? <Button size="sm" fullWidth className="!px-1" disabled={claiming !== null} onClick={() => claim(level)} aria-label={`Reclamar el premio del nivel ${level}`}>Reclamar</Button>
                          : <span className="flex h-9 items-center text-xs text-subtle">Nivel {level}</span>}
                      </div>
                      <div className="relative flex h-8 items-center justify-center" aria-hidden="true">
                        <span className={cn('absolute inset-y-[14px] -left-1 -right-1', reached ? 'bg-gold' : 'bg-line')} />
                        <span className={cn('relative flex h-8 w-8 items-center justify-center rounded-full border font-display text-sm font-extrabold tabular',
                          reached ? 'border-gold bg-gold text-ink' : 'border-line bg-surface2 text-muted')}>{level}</span>
                      </div>
                      <div className={cn('flex h-[132px] flex-col items-center justify-between rounded-2xl border p-2.5 text-center',
                        premium ? 'border-[#7a1f2b] bg-gradient-to-b from-[#4a1620] to-surface' : 'border-dashed border-line')}>
                        {premium && <>
                          <span className="text-[10px] font-bold uppercase tracking-wider text-gold">Premium</span>
                          <Reward reward={premium} />
                          <span className="text-[11px] text-subtle">Próximamente</span>
                        </>}
                      </div>
                    </li>
                  )
                })}
              </ol>
            </div>
          </section>

          <div className="flex flex-col gap-1 px-4 text-sm text-muted sm:px-6">
            <p className="font-semibold text-cream">Cómo subir de nivel</p>
            <p>Terminá partidas (10 de experiencia, hasta 5 por día), cumplí misiones diarias (30) y el desafío semanal (100).</p>
            <p>Lo que ganes y no reclames te llega solo al terminar la temporada.</p>
          </div>
        </>
      )}
    </main>
  )
}

const ICONS: Partial<Record<PassReward['kind'], string>> = { medal: '🎟️', accessory: '🧉', salon: '🃏', phrases: '💬' }

function Reward({ reward }: { reward: PassReward }) {
  return (
    <span className="flex flex-col items-center gap-1">
      {reward.kind === 'coins' ? <CoinIcon size={30} />
        : reward.kind === 'frame' ? <Avatar name="★" size={38} frame={reward.slug ?? 'temporada_campeon'} />
        : <span aria-hidden="true" className="text-3xl leading-none">{ICONS[reward.kind]}</span>}
      <span className="text-xs font-semibold leading-tight text-cream">
        {reward.kind === 'coins' ? `${reward.coins} monedas` : reward.label}
      </span>
    </span>
  )
}
