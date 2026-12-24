import { useMemo, useRef, useState } from 'react';
import type { Rating, Title } from '../types';
import { CATALOG, STARTERS } from './catalog';
import { discover, newSeed, shuffle, type Rec } from './recommend';
import type { Data } from './store';

/** `picks`: what you'd like. `discover`: well-known titles from genres and themes new to you. */
export type Mode = 'picks' | 'discover';

// Titles you've swiped past lately, oldest first, so the next deal leads with something else.
const SEEN_KEY = 'teli:seen:v1';
const SEEN_MAX = 60;
function loadSeen(): Set<string> {
  try {
    const a: unknown = JSON.parse(localStorage.getItem(SEEN_KEY) ?? '[]');
    return new Set(Array.isArray(a) ? a.filter((x): x is string => typeof x === 'string') : []);
  } catch {
    return new Set();
  }
}
function markSeen(id: string) {
  try {
    const a = [...loadSeen()].filter((x) => x !== id);
    a.push(id);
    localStorage.setItem(SEEN_KEY, JSON.stringify(a.slice(-SEEN_MAX)));
  } catch {
    /* storage unavailable: deals just won't avoid repeats */
  }
}

/**
 * Your recommendations, dealt in a varied order: a new deal on every load, switch of mode, or ask
 * for fresh ones. Your watchlist stays out. Hiding or rating one keeps the cards you've been
 * through as they are and re-deals what's ahead. With nothing rated yet, well-known titles to
 * rate first.
 */
export function useDeal(data: Data, ratings: Map<string, Rating>, recs: Rec[]) {
  const [mode, setMode] = useState<Mode>('picks');
  // What you've seen lately is read once per deal, so swiping doesn't reshuffle it.
  const [deal, setDeal] = useState(() => ({ seed: newSeed(), seen: loadSeen() }));
  const viewed = useRef<string[]>([]);
  const starting = ratings.size === 0;
  const dealt = useMemo<Rec[]>(() => {
    const dismissed = new Set(data.dismissed);
    if (starting) {
      const first = new Set<Title>([...STARTERS, ...CATALOG.slice(0, 60)]);
      return [...first].filter((t) => !dismissed.has(t.id)).slice(0, 40).map((title) => ({ title, score: 0 }));
    }
    if (mode === 'discover') return discover(ratings, dismissed, recs, deal.seed, deal.seen);
    const byId = new Map(recs.map((r) => [r.title.id, r]));
    const start = viewed.current.map((id) => byId.get(id)).filter((r): r is Rec => !!r);
    return shuffle(recs, deal.seed, deal.seen, [...data.dismissed].reverse(), start);
  }, [starting, mode, ratings, data.dismissed, recs, deal]);
  const feed = useMemo(() => {
    const saved = new Set(data.watchlist);
    return dealt.filter((r) => !saved.has(r.title.id));
  }, [dealt, data.watchlist]);

  return {
    feed,
    mode,
    /** Nothing rated yet: these are titles to rate, not picks. */
    starting,
    /** Changes with every new deal. */
    key: `${starting}${mode}${deal.seed}`,
    fresh(next: Mode = mode) {
      viewed.current = [];
      setMode(next);
      setDeal({ seed: newSeed(), seen: loadSeen() });
    },
    /** You've swiped as far as the last of `cards`. */
    reached(cards: string[]) {
      if (!cards.length) return;
      viewed.current = cards;
      markSeen(cards[cards.length - 1]);
    },
  };
}
