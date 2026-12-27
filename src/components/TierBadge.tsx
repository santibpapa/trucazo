import { TIERS } from '@/lib/season'

/** Rango de la temporada: nombre y de una a cinco marcas, para no depender del color. */
export default function TierBadge({ tier }: { tier: number }) {
  const info = TIERS[tier - 1]
  if (!info) return null
  return (
    <span
      className="inline-flex shrink-0 items-center gap-1 whitespace-nowrap rounded-full border px-2 py-0.5 text-[10px] font-bold leading-none"
      style={{ color: info.color, borderColor: `${info.color}66`, background: `${info.color}14` }}
    >
      <span aria-hidden="true" className="inline-flex items-end gap-px">
        {TIERS.map((t, i) => (
          <span key={t.name} className="w-[2px] rounded-full bg-current" style={{ height: 4 + i * 1.5, opacity: i < tier ? 1 : 0.25 }} />
        ))}
      </span>
      {info.name}
    </span>
  )
}
