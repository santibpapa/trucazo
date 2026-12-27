// Número de puesto; los tres primeros con color de medalla.
export default function RankBadge({ rank }: { rank: number }) {
  const podium: Record<number, string> = {
    1: 'bg-gradient-to-b from-[#E8CF84] to-[#A98532] text-ink border-[#8a6a2c]',
    2: 'bg-gradient-to-b from-[#d8dde3] to-[#9aa4b0] text-ink border-[#8b95a3]',
    3: 'bg-gradient-to-b from-[#e0a970] to-[#a56b3a] text-ink border-[#8a5526]',
  }
  const style = podium[rank] ?? 'bg-surface2 text-muted border-line'
  return (
    <span
      className={`shrink-0 inline-flex h-8 w-8 items-center justify-center rounded-full border font-display text-sm font-extrabold tabular ${style}`}
    >
      {rank}
    </span>
  )
}
