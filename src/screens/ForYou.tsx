import { useEffect, useMemo, useRef, useState } from 'react';
import { CATALOG, STARTERS, metaLine } from '../lib/catalog';
import { discover, newSeed, recommend, shuffle, type Rec } from '../lib/recommend';
import { useStore } from '../lib/store';
import { useNav } from '../nav';
import { BookmarkIcon, EyeSlashIcon, OrbitIcon, RocketIcon, SearchIcon, RefreshIcon, StarIcon } from '../components/Icons';
import { Poster } from '../components/Poster';
import { Screen, SectionHeader } from '../components/ui';

type Mode = 'picks' | 'discover';
const PAGE = 8;

// Titles you've scrolled past lately, oldest first, so the next feed leads with something else.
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
    /* storage unavailable: feeds just won't avoid repeats */
  }
}
/** How far past the first card you pull (in px, after resistance) before letting go refreshes. */
const PULL_AT = 70;

export function ForYou({ active, onSearch }: { active: boolean; onSearch: () => void }) {
  const { data, ratings } = useStore();
  const nav = useNav();
  const dismissed = useMemo(() => new Set(data.dismissed), [data.dismissed]);
  const recs = useMemo(() => recommend(ratings, dismissed), [ratings, dismissed]);
  const [mode, setMode] = useState<Mode>('picks');
  // A new deal on every load, switch between picks and Discover, and pull to refresh: a new seed,
  // plus what you've seen lately (read once per deal, so marking cards seen doesn't reshuffle the feed).
  const [deal, setDeal] = useState(() => ({ seed: newSeed(), seen: loadSeen() }));
  // The cards you've scrolled through in this feed. Hiding one keeps them as they are and
  // re-deals only what's ahead, steering clear of titles like the one you hid.
  const viewed = useRef<string[]>([]);
  const newDeal = () => {
    viewed.current = [];
    setDeal({ seed: newSeed(), seen: loadSeen() });
  };
  const dealt = useMemo(() => {
    if (mode === 'discover') return discover(ratings, dismissed, recs, deal.seed, deal.seen);
    const byId = new Map(recs.map((r) => [r.title.id, r]));
    const start = viewed.current.map((id) => byId.get(id)).filter((r): r is Rec => !!r);
    return shuffle(recs, deal.seed, deal.seen, [...data.dismissed].reverse(), start);
  }, [mode, ratings, dismissed, data.dismissed, recs, deal]);
  // What's on your watchlist stays out of the feed, and a card you save leaves it (the rest keep their order).
  const feed = useMemo(() => {
    const saved = new Set(data.watchlist);
    return dealt.filter((r) => !saved.has(r.title.id));
  }, [dealt, data.watchlist]);
  const lastSeen = useRef(-1);
  useEffect(() => {
    lastSeen.current = 0;
    if (feed[0]) markSeen(feed[0].title.id);
    // Only when a new feed is dealt, not when a card drops out of this one.
  }, [deal, mode]);
  const [limit, setLimit] = useState(PAGE);
  const scroller = useRef<HTMLDivElement>(null);
  const [pull, setPull] = useState(0);
  const hasFeed = ratings.size > 0;

  // Pulling down past the first card (or scrolling up past it with a wheel) deals a fresh feed.
  const refresh = useRef(() => {});
  refresh.current = () => {
    newDeal();
    setLimit(PAGE);
    scroller.current?.scrollTo({ top: 0 });
    nav.notify(mode === 'discover' ? 'New frontiers charted' : 'Fresh picks');
  };
  useEffect(() => {
    const el = scroller.current;
    if (!el) return;
    let startY: number | null = null;
    let dist = 0;
    let wheel = 0;
    let wheelTimer: ReturnType<typeof setTimeout> | undefined;
    const start = (e: TouchEvent) => {
      startY = el.scrollTop <= 0 ? e.touches[0].clientY : null;
      dist = 0;
    };
    const move = (e: TouchEvent) => {
      if (startY === null) return;
      const d = e.touches[0].clientY - startY;
      if (d <= 0 || el.scrollTop > 0) {
        startY = null;
        dist = 0;
        setPull(0);
        return;
      }
      dist = Math.min(110, d * 0.5);
      setPull(dist);
    };
    const end = () => {
      if (startY !== null && dist >= PULL_AT) refresh.current();
      startY = null;
      dist = 0;
      setPull(0);
    };
    const onWheel = (e: WheelEvent) => {
      if (el.scrollTop > 0 || e.deltaY >= 0) {
        wheel = 0;
        return;
      }
      wheel -= e.deltaY;
      clearTimeout(wheelTimer);
      wheelTimer = setTimeout(() => { wheel = 0; }, 400);
      if (wheel > 300) {
        wheel = 0;
        refresh.current();
      }
    };
    el.addEventListener('touchstart', start, { passive: true });
    el.addEventListener('touchmove', move, { passive: true });
    el.addEventListener('touchend', end);
    el.addEventListener('touchcancel', end);
    el.addEventListener('wheel', onWheel, { passive: true });
    return () => {
      clearTimeout(wheelTimer);
      el.removeEventListener('touchstart', start);
      el.removeEventListener('touchmove', move);
      el.removeEventListener('touchend', end);
      el.removeEventListener('touchcancel', end);
      el.removeEventListener('wheel', onWheel);
    };
  }, [hasFeed]);

  // Well-known titles to rate first, for someone who hasn't rated anything yet.
  const starters = useMemo(() => {
    const skip = (id: string) => dismissed.has(id) || data.watchlist.includes(id);
    const first = STARTERS.filter((t) => !skip(t.id));
    return [...first, ...CATALOG.filter((t) => !skip(t.id) && !first.includes(t))].slice(0, 9);
  }, [dismissed, data.watchlist]);

  if (ratings.size === 0) {
    return (
      <Screen title="For You" active={active}>
        <div className="hero-card">
          <div className="hero-planet" aria-hidden="true"><i /></div>
          <h2>Your voyage starts here.</h2>
          <p>Rate what you've watched as good, ok or bad. Teli maps your taste and charts what to watch next.</p>
          <button className="primary-btn" onClick={onSearch}><SearchIcon size={16} /> Search the library</button>
        </div>
        <SectionHeader title="Seen any of these?" subtitle="Tap one to rate it" />
        <div className="grid">
          {starters.map((t) => (
            <button key={t.id} className="grid-item" onClick={() => nav.openRate(t.id)}>
              <Poster t={t} size="md" />
              <span className="card-title">{t.title}</span>
            </button>
          ))}
        </div>
      </Screen>
    );
  }

  const discovering = mode === 'discover';
  const switchMode = () => {
    const next = discovering ? 'picks' : 'discover';
    setMode(next);
    newDeal();
    setLimit(PAGE);
    scroller.current?.scrollTo({ top: 0 });
    nav.notify(next === 'discover' ? 'Discover on: genres and themes new to you' : 'Back to your usual picks');
  };

  return (
    <Screen title={discovering ? 'Discover' : 'For You'} active={active} className="feed" scrollRef={scroller}
      onScroll={(el) => {
        const h = el.querySelector<HTMLElement>('.reel')?.offsetHeight || el.clientHeight;
        const i = Math.round(el.scrollTop / h);
        if (i !== lastSeen.current && feed[i]) {
          lastSeen.current = i;
          markSeen(feed[i].title.id);
          if (i + 1 > viewed.current.length) viewed.current = feed.slice(0, i + 1).map((r) => r.title.id);
        }
        if (el.scrollTop + el.clientHeight * 2.5 > el.scrollHeight) setLimit((n) => Math.min(n + PAGE, feed.length));
      }}>
      <div className="feed-float">
        {pull > 0 && (
          <span className={`pull-hint ${pull >= PULL_AT ? 'ready' : ''}`} style={{ ['--pull' as string]: `${pull}px` }} aria-hidden="true">
            <RefreshIcon size={15} style={{ transform: `rotate(${(pull / PULL_AT) * 270}deg)` }} />
            {pull >= PULL_AT ? 'Release for new picks' : 'Pull for new picks'}
          </span>
        )}
        <button className={`discover-tag ${discovering ? 'on' : ''}`} onClick={switchMode} aria-pressed={discovering}>
          <RocketIcon size={15} /> Discover
        </button>
      </div>
      {feed.slice(0, limit).map((r) => (
        <Reel key={`${mode}-${deal.seed}-${r.title.id}`} rec={r} discovering={discovering} />
      ))}
      {limit >= feed.length && (
        <div className="reel reel-end">
          <OrbitIcon size={40} />
          <h2>{feed.length ? 'Edge of the known universe' : 'Nothing out here yet'}</h2>
          <p>{discovering
            ? 'You’ve seen every frontier we can chart right now. Rate more titles to open new ones.'
            : 'Rate more titles and new picks will appear, or go looking somewhere new.'}</p>
          <button className="primary-btn" onClick={switchMode}>{discovering ? 'Back to your picks' : 'Turn on Discover'}</button>
        </div>
      )}
    </Screen>
  );
}

/** One recommendation, filling the screen: art behind, details and actions over the bottom. */
function Reel({ rec, discovering }: { rec: Rec; discovering: boolean }) {
  const { toggleWatchlist, toggleDismissed } = useStore();
  const nav = useNav();
  const t = rec.title;
  const hide = () => {
    toggleDismissed(t.id);
    nav.notify(`Hid ${t.title}`, () => toggleDismissed(t.id));
  };
  // Saved titles leave the feed, like hidden ones.
  const save = () => {
    toggleWatchlist(t.id);
    nav.notify(`Saved ${t.title} to your watchlist`, () => toggleWatchlist(t.id));
  };
  return (
    <article className={`reel ${discovering ? 'discovering' : ''}`} aria-label={t.title}>
      <Poster t={t} size="fill" />
      <button className="reel-hit" onClick={() => nav.openDetail(t.id)} aria-label={`${t.title}: details`} />
      <div className="reel-info">
        {discovering && <div className="frontier">{rec.frontier?.map((f) => <span key={f}>{f}</span>)}</div>}
        <h2>{t.title}</h2>
        <p>{metaLine(t, 3)}</p>
        {!discovering && rec.because && <p className="reel-why">Because you liked {rec.because.title}</p>}
        {discovering && <p className="reel-why">New territory for you{rec.close ? ', but close to things you love' : ''}</p>}
        <div className="reel-actions">
          <button className="reel-btn primary" onClick={() => nav.openRate(t.id)}><StarIcon size={16} /> Seen it</button>
          <button className="reel-btn" onClick={save}>
            <BookmarkIcon size={17} /> Save
          </button>
          <button className="reel-btn icon" onClick={hide} aria-label="Not interested"><EyeSlashIcon size={17} /></button>
        </div>
      </div>
    </article>
  );
}
