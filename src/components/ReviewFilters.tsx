import type { ReactNode } from 'react';
import type { Verdict } from '../types';
import { VERDICTS, VERDICT_LABEL, type ReviewFilter } from '../lib/rating';
import { trackFilter } from '../lib/track';
import { MehIcon, PauseIcon, RefreshIcon, ThumbIcon } from './Icons';
import { Tile } from './ui';

const COLOR: Record<Verdict, string> = { good: 'var(--liked)', ok: 'var(--fine)', bad: 'var(--disliked)', dnf: 'var(--quit)' };
const ICON: Record<Verdict, ReactNode> = {
  good: <ThumbIcon size={20} />, ok: <MehIcon size={20} />, bad: <ThumbIcon size={20} down />, dnf: <PauseIcon size={20} />,
};

const toggle = <T,>(xs: T[], x: T) => (xs.includes(x) ? xs.filter((y) => y !== x) : [...xs, x]);

/** Filters for your ratings: verdicts (any of the ones picked) and would watch again. */
export function ReviewFilterGroups({ value, onChange }: { value: ReviewFilter; onChange: (f: ReviewFilter) => void }) {
  const n = value.verdicts.length + (value.again ? 1 : 0);
  return (
    <section aria-label="Rating">
      <h3>Rating{n > 0 && <b>{n}</b>}</h3>
      <div className="tiles rating">
        {VERDICTS.map((v) => (
          <Tile key={v} icon={ICON[v]} color={COLOR[v]} label={VERDICT_LABEL[v]} on={value.verdicts.includes(v)}
            onClick={() => { onChange({ ...value, verdicts: toggle(value.verdicts, v) }); trackFilter('Rating', v, !value.verdicts.includes(v)); }} />
        ))}
        <Tile icon={<RefreshIcon size={20} />} label="Would rewatch" on={value.again}
          onClick={() => { onChange({ ...value, again: !value.again }); trackFilter('Rating', 'Would rewatch', !value.again); }} />
      </div>
    </section>
  );
}
