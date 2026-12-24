import type { Verdict } from '../types';
import { VERDICTS, VERDICT_LABEL, type ReviewFilter } from '../lib/rating';

const COLOR: Record<Verdict, string> = { good: 'var(--liked)', ok: 'var(--fine)', bad: 'var(--disliked)', dnf: 'var(--quit)' };

const toggle = <T,>(xs: T[], x: T) => (xs.includes(x) ? xs.filter((y) => y !== x) : [...xs, x]);

/** Filter groups for your ratings: verdicts and would watch again. */
export function ReviewFilterGroups({ value, onChange }: { value: ReviewFilter; onChange: (f: ReviewFilter) => void }) {
  return (
    <div className="filter-group" role="group" aria-label="Rating">
      <p className="filter-label">Rating{value.verdicts.length > 1 ? ' · any of these' : ''}</p>
      <div className="genre-wrap">
        {VERDICTS.map((v) => (
          <button key={v} className={`chip toggle ${value.verdicts.includes(v) ? 'on' : ''}`} style={{ ['--c' as string]: COLOR[v] }}
            onClick={() => onChange({ ...value, verdicts: toggle(value.verdicts, v) })} aria-pressed={value.verdicts.includes(v)}>
            {VERDICT_LABEL[v]}
          </button>
        ))}
        <button className={`chip toggle ${value.again ? 'on' : ''}`} style={{ ['--c' as string]: 'var(--accent-2)' }}
          onClick={() => onChange({ ...value, again: !value.again })} aria-pressed={value.again}>
          Would watch again
        </button>
      </div>
    </div>
  );
}
