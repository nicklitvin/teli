import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import type { MediaType, Title, Verdict } from '../types';
import { BY_ID, CATALOG, GENRE_COLORS, ORDER, metaLine } from '../lib/catalog';
import { NO_FILTER, VERDICTS, byVerdict, countVerdicts, filtering, passes, verdictSummary, type ReviewFilter } from '../lib/rating';
import { useDeal, type Mode } from '../lib/deal';
import { recommend, type Rec } from '../lib/recommend';
import { normalize, search } from '../lib/search';
import { HAS_MAP, hoodOf, sky, syncSky, type Hood } from '../lib/skymap';
import { useStore } from '../lib/store';
import { UNIVERSE, keysOf, type Dimension } from '../lib/taste';
import { useNav } from '../nav';
import { AddTitle } from '../components/AddTitle';
import { BookmarkIcon, CheckIcon, ClockIcon, EyeSlashIcon, FilmIcon, FilterIcon, GearIcon, GridIcon, HourglassIcon, ImageIcon, LetterIcon, PlusIcon, SparklesIcon, StarIcon, TrophyIcon, TvIcon, XIcon } from '../components/Icons';
import { Poster, VerdictBadge } from '../components/Poster';
import { ReviewFilterGroups } from '../components/ReviewFilters';
import { SkyMap, ZoomControl, type FlyTo, type Zoomer } from '../components/SkyMap';
import { Sheet } from '../components/Sheet';
import { SkyDock, type DockHandle } from '../components/SkyDock';
import { Screen, Tile } from '../components/ui';

const MAX_RESULTS = 80;
const MAX_PICKS = 300; // far more than anyone swipes through in one go
/** What the row of cards holds. One at a time: your picks, picks from new ground, what you've rated or what you've saved. */
type Source = Mode | 'watched' | 'saved';
const SOURCES: { value: Source; label: string; hint: string; Icon: typeof StarIcon }[] = [
  { value: 'picks', label: 'For you', hint: 'From your ratings', Icon: SparklesIcon },
  { value: 'discover', label: 'Discover', hint: 'New ground', Icon: StarIcon },
  { value: 'watched', label: 'Watched', hint: 'What you’ve rated', Icon: CheckIcon },
  { value: 'saved', label: 'Saved', hint: 'Your watchlist', Icon: BookmarkIcon },
];
/** The order of what you've watched or saved. */
type Sort = 'new' | 'old' | 'best';
const SORTS: { value: Sort; label: string; Icon: typeof StarIcon }[] = [
  { value: 'new', label: 'Recent', Icon: ClockIcon }, { value: 'old', label: 'Oldest', Icon: HourglassIcon }, { value: 'best', label: 'Best', Icon: TrophyIcon },
];
const shortDate = (at: number) => new Date(at).toLocaleDateString(undefined, {
  month: 'short', day: 'numeric', ...(new Date(at).getFullYear() === new Date().getFullYear() ? {} : { year: 'numeric' }),
});
const TYPES: { value: MediaType | null; label: string; Icon: typeof StarIcon }[] = [
  { value: null, label: 'All', Icon: GridIcon }, { value: 'movie', label: 'Movies', Icon: FilmIcon }, { value: 'tv', label: 'Shows', Icon: TvIcon },
];

const DECADES = [...UNIVERSE.decades].reverse();
const themeName = (k: string) => k[0].toUpperCase() + k.slice(1).replace(/-/g, ' ');

/** Deals a list out over `n` rows, so its first entries all start on the left. */
const rows = (xs: string[], n: number) => Array.from({ length: n }, (_, r) => xs.filter((_, i) => i % n === r));

/** How you like the map drawn, remembered on this device. */
function usePref<T extends string>(key: string, initial: T, ok: readonly T[]) {
  const [v, setV] = useState<T>(() => {
    try {
      const s = localStorage.getItem(key) as T | null;
      return s && ok.includes(s) ? s : initial;
    } catch {
      return initial;
    }
  });
  useEffect(() => {
    try {
      localStorage.setItem(key, v);
    } catch { /* private mode: just this visit */ }
  }, [key, v]);
  return [v, setV] as const;
}

/** How many pixels of the bottom of the page the on-screen keyboard covers. */
function useKeyboard(active: boolean) {
  const [px, setPx] = useState(0);
  useEffect(() => {
    const vv = window.visualViewport;
    if (!vv || !active) return;
    const read = () => {
      // Pinch-zooming the page shrinks the viewport too; that isn't a keyboard.
      const hidden = vv.scale > 1.05 ? 0 : window.innerHeight - vv.height;
      const up = hidden > 100;
      // The bar rides above the keyboard, so undo the page scroll iOS does to reveal a field.
      if (up && window.scrollY) window.scrollTo(0, 0);
      setPx(up ? Math.max(0, Math.round(hidden - vv.offsetTop)) : 0);
    };
    read();
    vv.addEventListener('resize', read);
    vv.addEventListener('scroll', read);
    return () => {
      vv.removeEventListener('resize', read);
      vv.removeEventListener('scroll', read);
      setPx(0);
    };
  }, [active]);
  return px;
}

const DIMS: { value: Dimension; label: string }[] = [
  { value: 'genres', label: 'Genres' },
  { value: 'decades', label: 'Decades' },
  { value: 'themes', label: 'Themes' },
  { value: 'makers', label: 'Creators' },
];

/** What's highlighted: any number of picks in each section. */
type Picks = Record<Dimension, string[]>;
const NO_PICKS: Picks = { genres: [], themes: [], decades: [], makers: [] };
const pickList = (p: Picks) => DIMS.flatMap(({ value }) => p[value].map((k) => ({ dim: value, k })));

/** Titles matching the picks: any of a section's picks, and every section that has one. */
function matches(p: Picks, t: Title) {
  return DIMS.every(({ value }) => !p[value].length || keysOf(value, t).some((k) => p[value].includes(k)));
}

/** Your good / ok / bad split in a group, as a small bar. */
function VerdictMix({ n }: { n: Record<Verdict, number> }) {
  return (
    <span className="mix" role="img" aria-label={verdictSummary(n)}>
      {VERDICTS.filter((v) => n[v]).map((v) => <i key={v} className={`v-${v}`} style={{ flexGrow: n[v] }} />)}
    </span>
  );
}

/** What the card at the bottom is showing: a title you tapped or a neighbourhood. */
type Focus = { kind: 'title'; i: number } | { kind: 'hood'; hood: Hood } | null;

/**
 * The galaxy, Teli's home: every title in the library on one map, similar ones together, your
 * ratings lit up as constellations. Your picks sit in a row of cards at the bottom; swipe them and
 * the map flies from one to the next. Under them, one row: search (whose results take the picks'
 * place), filters and zoom. The filters narrow the cards and light up what matches on the map; they
 * also choose between For you, Discover, Watched and Saved, and how the map is drawn.
 * Only titles and neighbourhoods whose names are showing can be tapped.
 */
export function TasteMap({ active, onSettings }: { active: boolean; onSettings: () => void }) {
  const { data, ratings, toggleWatchlist, toggleDismissed } = useStore();
  const nav = useNav();
  syncSky();
  const [picks, setPicks] = useState<Picks>(NO_PICKS);
  const [type, setType] = useState<MediaType | null>(null);
  /** The cards hold what you've rated (with only those on the map) or saved, instead of your picks. */
  const [own, setOwn] = useState<'watched' | 'saved' | null>(null);
  const watchedOnly = own === 'watched';
  const [sort, setSort] = useState<Sort>('new');
  const [rf, setRf] = useState<ReviewFilter>(NO_FILTER);
  const [zoomedIn, setZoomedIn] = useState(false);
  const [filterOpen, setFilterOpen] = useState(false);
  // Filter sections but genres start folded so the panel stays short; one with picks says how many.
  const closeFilters = useCallback(() => setFilterOpen(false), []);
  const [focus, setFocus] = useState<Focus>(null);
  const [fly, setFly] = useState<FlyTo | null>(null);
  const zoomer = useRef<Zoomer | null>(null);
  const finder = useRef<DockHandle>(null);
  /** The title whose card is in the middle of the row. */
  const [hit, setHit] = useState<number | null>(null);
  const [query, setQuery] = useState('');
  const [adding, setAdding] = useState(false);
  const keyboard = useKeyboard(active);
  const [names, setNames] = usePref<'on' | 'off'>('teli:sky-names', 'on', ['on', 'off']);
  const [posters, setPosters] = usePref<'on' | 'off'>('teli:sky-posters', 'off', ['on', 'off']);
  const goTo = (f: Omit<FlyTo, 'key'> | null) => f && setFly({ ...f, key: Date.now() });
  const goToTitle = (i: number) => goTo({ x: sky.x[i], y: sky.y[i], w: 0.03, h: 0.03 });

  // How much of the map the search bar, cards and keyboard cover, so flights land in the clear part.
  const dock = useRef<HTMLDivElement>(null);
  const [cover, setCover] = useState(0);
  useLayoutEffect(() => {
    const el = dock.current;
    if (!el || !active) return;
    const measure = () => {
      const page = el.closest('.screen')!.getBoundingClientRect();
      if (page.height) setCover(Math.round(page.bottom - el.getBoundingClientRect().top));
    };
    measure();
    const ro = new ResizeObserver(measure);
    ro.observe(el);
    return () => ro.disconnect();
  }, [active, keyboard]);
  // The keyboard came or went while looking at a result: bring it back to the middle, unless it
  // went because you touched the map to move it yourself.
  const touched = useRef(0);
  useEffect(() => {
    if (hit === null || focus || performance.now() - touched.current < 1000) return;
    const t = setTimeout(() => goToTitle(hit), 80);
    return () => clearTimeout(t);
  }, [keyboard]);

  const shownRatings = useMemo(
    () => (filtering(rf) ? new Map([...ratings].filter(([, r]) => passes(r, rf))) : ratings),
    [ratings, rf],
  );
  const seen = useMemo(() => new Set([...ratings.keys()].map((id) => ORDER.get(id)!).filter((i) => i !== undefined)), [ratings]);
  const watch = useMemo(() => new Set(data.watchlist), [data.watchlist]);
  const dismissed = useMemo(() => new Set(data.dismissed), [data.dismissed]);
  const recs = useMemo(() => recommend(ratings, dismissed), [ratings, dismissed]);
  const deal = useDeal(data, ratings, recs);

  // The highlighted titles, by their place on the map.
  const picked = pickList(picks);
  const source: Source = own ?? deal.mode;
  const looking = picked.length > 0 || !!type;
  // Clearing what narrows the cards leaves what they are (picks, Discover or Watched) alone.
  const narrowing = picked.length + (type ? 1 : 0) + rf.verdicts.length + (rf.again ? 1 : 0);
  const filterCount = narrowing + (source === 'picks' ? 0 : 1);
  const highlight = useMemo(() => {
    if (!pickList(picks).length && !type) return null;
    const s = new Set<number>();
    for (let i = 0; i < sky.n; i++) if ((!type || CATALOG[i].type === type) && matches(picks, CATALOG[i])) s.add(i);
    return s;
  }, [picks, type]);

  /** Adds or removes a pick. */
  const togglePick = (dim: Dimension, k: string) => {
    setPicks({ ...picks, [dim]: picks[dim].includes(k) ? picks[dim].filter((x) => x !== k) : [...picks[dim], k] });
    setFocus(null);
  };

  // The row of cards: what you searched for (among what you've watched, with Watched on); your
  // ratings; or your picks. The filters narrow all of them, and with few of your picks left, the
  // best known that match follow.
  const { feed } = deal;
  const typed = query.trim();
  const matching = useMemo<Rec[]>(() => {
    const fits = (t: Title) => (!type || t.type === type) && matches(picks, t);
    const asRec = (title: Title): Rec => ({ title, score: 0 });
    if (typed) {
      const found = search(typed, { type: type ?? undefined }, narrowing || own ? CATALOG.length : MAX_RESULTS);
      // Words in your own notes count too, among what you've watched.
      const q = normalize(typed);
      const noted = watchedOnly ? [...ratings.values()].filter((r) => r.note && normalize(r.note).includes(q)).map((r) => BY_ID.get(r.id)!) : [];
      return [...new Set([...found, ...noted])].filter((t) => {
        if (!t || !fits(t)) return false;
        const r = ratings.get(t.id);
        return own === 'saved' ? watch.has(t.id) : !watchedOnly || (!!r && passes(r, rf));
      }).slice(0, MAX_RESULTS).map(asRec);
    }
    if (own) {
      const at = (id: string) => (watchedOnly ? ratings.get(id)!.at : data.saved[id] ?? 0);
      const ids = watchedOnly ? [...ratings.values()].filter((r) => passes(r, rf)).map((r) => r.id) : data.watchlist;
      return [...ids]
        .sort((a, b) => (sort === 'old' ? at(a) - at(b) : watchedOnly && sort === 'best' ? byVerdict(ratings.get(a)!, ratings.get(b)!) : at(b) - at(a)))
        .map((id) => BY_ID.get(id)!).filter((t) => t && fits(t)).map(asRec);
    }
    const out = feed.filter((r) => fits(r.title)).slice(0, MAX_PICKS);
    // Discover stays new ground, however few match.
    if (looking && deal.mode === 'picks') {
      const have = new Set(out.map((r) => r.title.id));
      for (const t of CATALOG) {
        if (out.length >= MAX_PICKS) break;
        if (fits(t) && !have.has(t.id) && !ratings.has(t.id) && !dismissed.has(t.id) && !watch.has(t.id)) out.push(asRec(t));
      }
    }
    return out;
    // Titles you add join the catalog, so search again when one is added.
  }, [typed, type, picks, own, sort, rf, deal.mode, ratings, feed, dismissed, watch, data.saved, data.custom.length]);
  const dealKey = JSON.stringify([typed, type, picks, rf, own ? `${own}${typed ? '' : sort}` : typed ? '' : deal.key]);
  // Whatever you've swiped to stays where it is, even once you've rated, saved or hidden it; only
  // the cards you haven't reached yet change. Kept for each set, to come back to after a search.
  const reached = useRef(new Map<string, { cards: Rec[]; typed: boolean }>());
  const items = useMemo<Rec[]>(() => {
    const kept = (reached.current.get(dealKey)?.cards ?? []).filter((r) => ORDER.has(r.title.id));
    const have = new Set(kept.map((r) => r.title.id));
    return [...kept, ...matching.filter((r) => !have.has(r.title.id))];
  }, [matching, dealKey]);
  const pins = useMemo(() => items.map((r) => ORDER.get(r.title.id)!), [items]);

  /** Titles to try in a group: your recommendations there first, then its best-known titles you haven't rated. */
  const suggest = (inGroup: (t: Title, i: number) => boolean): Title[] => {
    const fromRecs = recs.filter((r) => inGroup(r.title, ORDER.get(r.title.id)!)).slice(0, 10).map((r) => r.title);
    const seen = new Set(fromRecs.map((t) => t.id));
    const out = [...fromRecs];
    for (let i = 0; i < sky.n && out.length < 12; i++) {
      const t = CATALOG[i];
      if (!seen.has(t.id) && !ratings.has(t.id) && !dismissed.has(t.id) && inGroup(t, i)) out.push(t);
    }
    return out;
  };

  const clearFilters = () => {
    setRf(NO_FILTER);
    setPicks(NO_PICKS);
    setType(null);
  };
  /** Your place in your picks is kept while you look at what you've watched or saved. */
  const showSource = (v: Source) => {
    const mine = v === 'watched' || v === 'saved';
    setOwn(mine ? v : null);
    if (v !== 'watched') setRf(NO_FILTER);
    if (v === 'saved' && sort === 'best') setSort('new');
    if (!mine && v !== deal.mode) deal.fresh(v);
    setFocus(null);
  };
  const count = `${items.length.toLocaleString()}${(typed ? items.length >= MAX_RESULTS : !own && items.length >= MAX_PICKS) ? '+' : ''}`;
  const kind = typed ? 'result' : own ?? 'pick';

  // The card: a tapped title wins, then a neighbourhood. Highlighting only changes the map.
  /** A title's card: in the row, or (with a way to close it) from a tap on the map. */
  const titleCard = ({ title: t, because, frontier, close }: Rec, onClose?: () => void) => {
    const r = ratings.get(t.id);
    const saved = watch.has(t.id);
    const hood = hoodOf(ORDER.get(t.id)!);
    const hidden = dismissed.has(t.id);
    const inRow = !typed && !onClose;
    const why = hidden ? 'Not interested' : frontier?.length ? `New to you: ${frontier.join(', ')}${close ? ', but close to things you love' : ''}`
      : because ? `Because you liked ${because.title}`
        : !inRow ? null
          : watchedOnly ? (!r ? 'Not rated' : r.pending ? 'Needs a quick review' : [shortDate(r.at), r.note && `“${r.note}”`].filter(Boolean).join(' · '))
          : own ? (r ? 'Watched' : !saved ? 'Removed' : data.saved[t.id] ? `Saved ${shortDate(data.saved[t.id])}` : 'Saved') : deal.starting ? 'Seen it? Rate it to get your first picks' : 'Matches your filters';
    // The same icon as in the filters, so each card says which of them you're looking at.
    const Icon = !hidden && inRow ? SOURCES.find((x) => x.value === source)!.Icon : null;
    return (
      <div className={`sky-card title-card ${hidden ? 'hid' : ''}`} key={t.id}>
        <button className="sky-card-main" onClick={() => nav.openDetail(t.id)} aria-label={`${t.title}: details`}>
          <Poster t={t} size="md" />
        </button>
        <div className="title-card-side">
          <button className="sky-card-text" onClick={() => nav.openDetail(t.id)}>
            <strong>{t.title}</strong>
            <small>{metaLine(t)}</small>
            {why ? <small className="sky-why">{Icon && <Icon size={13} />}<span>{why}</span></small>
              : hood && <small className="sky-hood" style={{ ['--c' as string]: hood.color }}><i />{hood.label}</small>}
          </button>
          <div className="sky-card-actions">
            {r ? <VerdictBadge rating={r} size="md" /> : (
              <>
                <button className="rate-btn" onClick={() => nav.openRate(t.id)}>Rate</button>
                <button className={`icon-btn glass ${saved ? 'on' : ''}`} aria-label={saved ? 'Remove from watchlist' : 'Save to watchlist'} aria-pressed={saved}
                  onClick={() => toggleWatchlist(t.id)}>
                  <BookmarkIcon size={16} filled={saved} />
                </button>
                <button className={`icon-btn glass ${hidden ? 'on' : ''}`} aria-label="Not interested" aria-pressed={hidden}
                  onClick={() => toggleDismissed(t.id)}>
                  <EyeSlashIcon size={16} />
                </button>
              </>
            )}
          </div>
        </div>
        {onClose && <button className="icon-btn ghost card-close" onClick={onClose} aria-label="Close"><XIcon size={14} /></button>}
      </div>
    );
  };
  // After the last card: add what you searched for, or start over.
  const end = typed ? (
    <button className="deck-add" onClick={() => setAdding(true)}>
      <PlusIcon size={16} />
      <span>{items.length ? 'Can’t find it?' : 'No matches.'} <b>Add “{typed}”</b></span>
    </button>
  ) : !items.length && narrowing ? (
    <button className="deck-add" onClick={clearFilters}><span>Nothing matches. <b>Clear filters</b></span></button>
  ) : own ? (
    <button className="deck-add" onClick={() => showSource('picks')}><span>{items.length ? 'That’s everything.' : `Nothing ${own} yet.`} <b>Back to For you</b></span></button>
  ) : (
    <p className="deck-add"><span>That’s all for now. Rate a few more to get new picks.</span></p>
  );
  let card = null;
  if (focus?.kind === 'title') {
    card = titleCard({ title: CATALOG[focus.i], score: 0 }, () => setFocus(null));
  } else if (focus?.kind === 'hood') {
    const hood = focus.hood;
    const inGroup = (_: Title, i: number | undefined) => i !== undefined && i < sky.n && sky.c[i] === hood.id;
    const mine = [...ratings.values()].filter((r) => inGroup(BY_ID.get(r.id)!, ORDER.get(r.id)));
    const n = countVerdicts(mine);
    const picks = suggest(inGroup);
    card = (
      <div className="sky-card group-card" key={`h${hood.id}`} style={{ ['--c' as string]: hood.color }}>
        <div className="group-head">
          <span className="swatch" />
          <div>
            <strong>{hood.label}</strong>
            <small>{hood.n.toLocaleString()} titles · {mine.length ? `you've rated ${mine.length}` : 'none rated yet'}</small>
          </div>
          {mine.length > 0 && <VerdictMix n={n} />}
          <button className="icon-btn ghost" onClick={() => setFocus(null)} aria-label="Close"><XIcon size={14} /></button>
        </div>
        {picks.length > 0 && (
          <div className="sky-shelf">
            {picks.map((t) => (
              <button key={t.id} className="sky-pick" onClick={() => { setFocus({ kind: 'title', i: ORDER.get(t.id)! }); goToTitle(ORDER.get(t.id)!); }}>
                <Poster t={t} size="sm" />
                <span>{t.title}</span>
              </button>
            ))}
          </div>
        )}
      </div>
    );
  }

  return (
    <Screen title="Galaxy" active={active} className="sky">
      {HAS_MAP ? (
        <div className="sky-stage" onPointerDownCapture={() => {
          touched.current = performance.now();
          finder.current?.blur();
        }}>
        <SkyMap ratings={shownRatings} seen={seen} watch={watch} highlight={highlight} size={sky.n}
          selected={focus?.kind === 'title' ? focus.i : focus ? null : hit} pins={pins.length ? pins.slice(0, MAX_RESULTS) : null} fly={fly} bottom={cover}
          watchedOnly={watchedOnly} onFull={setZoomedIn} names={names === 'on'} posters={posters === 'on'} focusHood={focus?.kind === 'hood' ? focus.hood.id : null}
          onHood={(h) => setFocus({ kind: 'hood', hood: h })} zoom={zoomer}
          onPick={(i) => {
            // A title in the row comes up there; anything else gets its own card.
            if (i !== null && finder.current?.show(i)) return;
            setFocus(i === null ? (focus?.kind === 'hood' ? focus : null) : { kind: 'title', i });
          }} />
        </div>
      ) : (
        <p className="theater-empty">The map needs rebuilding: run <code>npm run map</code>.</p>
      )}

      <div className="sky-bottom" style={keyboard ? { bottom: keyboard + 8 } : undefined}>
        <div className="sky-dock" ref={dock}>
          {card}
          <SkyDock ref={finder} active={active} covered={!!focus} query={query} items={items} dealKey={dealKey}
            placeholder={own ? `Search ${own}` : 'Search'}
            card={(r) => titleCard(r)} end={end}
            onQuery={(q) => {
              setQuery(q);
              setFocus(null);
              setFilterOpen(false);
            }}
            onLand={(k, jump) => {
              setHit(k === null ? null : pins[k]);
              if (k === null) return;
              const far = Math.max(k + 1, reached.current.get(dealKey)?.cards.length ?? 0);
              const cards = items.slice(0, far);
              for (const [key, set] of reached.current) if (set.typed) reached.current.delete(key);
              reached.current.set(dealKey, { cards, typed: !!typed });
              if (!typed && !own) deal.reached(cards.map((r) => r.title.id), items[k].title.id);
              if (!jump) return;
              setFocus(null);
              goToTitle(pins[k]);
            }}
            onScrub={(a, b, k) => zoomer.current?.scrub(a, b, k)}
            tools={(
              <>
                <button className={`dock-btn ${filterOpen || filterCount ? 'on' : ''}`} onClick={() => setFilterOpen((v) => !v)}
                  aria-expanded={filterOpen} aria-label={filterCount ? `Filters, ${filterCount} on` : 'Filters'}>
                  <FilterIcon size={19} />
                  {filterCount > 0 && <b>{filterCount}</b>}
                </button>
                {HAS_MAP && <ZoomControl zoom={zoomer} out={zoomedIn} />}
                {/* Steps aside while you search, to leave room for what you type. */}
                {!query && <button className="dock-btn" onClick={onSettings} aria-label="Settings"><GearIcon size={20} /></button>}
              </>
            )} />
        </div>
      </div>
      {createPortal(
        <Sheet open={filterOpen} onClose={closeFilters} z={35} label="Filters">
          <div className="filters">
            <header className="filters-head">
              <h2>Filters</h2>
              {filterCount > 0 && <button className="filters-reset" onClick={() => { clearFilters(); setSort('new'); showSource('picks'); }}>Reset</button>}
              <button className="icon-btn" onClick={closeFilters} aria-label="Close filters"><XIcon size={15} strokeWidth={2.6} /></button>
            </header>
            <div className="filters-body">
              <section aria-label="Show me">
                <h3>Show me</h3>
                <div className="tiles" role="radiogroup" aria-label="Show me">
                  {SOURCES.map(({ value, label, hint, Icon }) => (
                    <Tile key={value} radio icon={<Icon size={20} />} label={label} hint={hint} on={source === value} onClick={() => showSource(value)} />
                  ))}
                </div>
              </section>
              {own && (
                <section aria-label="Sort">
                  <h3>Sort</h3>
                  <div className={`tiles ${watchedOnly ? 'three' : ''}`} role="radiogroup" aria-label="Sort">
                    {(watchedOnly ? SORTS : SORTS.slice(0, 2)).map(({ value, label, Icon }) => (
                      <Tile key={value} radio icon={<Icon size={20} />} label={label} on={sort === value} onClick={() => { setSort(value); setFocus(null); }} />
                    ))}
                  </div>
                </section>
              )}
              {watchedOnly && <ReviewFilterGroups value={rf} onChange={setRf} />}
              <section aria-label="Type">
                <h3>Type</h3>
                <div className="tiles three" role="radiogroup" aria-label="Type">
                  {TYPES.map(({ value, label, Icon }) => (
                    <Tile key={label} radio icon={<Icon size={20} />} label={label} on={type === value} onClick={() => { setType(value); setFocus(null); }} />
                  ))}
                </div>
              </section>
              {DIMS.map(({ value, label }) => {
                const n = picks[value].length;
                return (
                  <section key={value} aria-label={label}>
                    <h3>{label}{n > 0 && <b>{n}</b>}</h3>
                    <div className="filter-scroll">
                      {rows(value === 'decades' ? DECADES : UNIVERSE[value], value === 'decades' ? 1 : 2).map((row, r) => (
                        <div key={r}>
                          {row.map((k) => {
                            const on = picks[value].includes(k);
                            return value === 'genres' ? (
                              <Tile key={k} color={GENRE_COLORS[k]} label={k} on={on} onClick={() => togglePick(value, k)} />
                            ) : (
                              <button key={k} aria-pressed={on} className={`pick ${on ? 'on' : ''}`} onClick={() => togglePick(value, k)}>
                                {value === 'themes' ? themeName(k) : k}
                              </button>
                            );
                          })}
                        </div>
                      ))}
                    </div>
                  </section>
                );
              })}
              <section aria-label="Map">
                <h3>Map</h3>
                <div className="tiles">
                  <Tile icon={<LetterIcon size={20} />} label="Names" hint="Label the dots" on={names === 'on'} onClick={() => setNames(names === 'on' ? 'off' : 'on')} />
                  {/* Posters go with the names, so turning them on brings the names back. */}
                  <Tile icon={<ImageIcon size={20} />} label="Posters" hint="Art by each name" on={posters === 'on' && names === 'on'}
                    onClick={() => {
                      setPosters(posters === 'on' && names === 'on' ? 'off' : 'on');
                      setNames('on');
                    }} />
                </div>
              </section>
            </div>
            <footer className="filters-foot">
              <button onClick={closeFilters} aria-live="polite">{items.length ? `Show ${count} ${kind}${!(own && !typed) && items.length > 1 ? 's' : ''}` : 'No matches'}</button>
            </footer>
          </div>
        </Sheet>, document.body)}
      {createPortal(
        <Sheet open={adding} onClose={() => setAdding(false)} z={55} label="Add a title">
          {adding && (
            <AddTitle initial={typed} type={type ?? undefined} onClose={() => setAdding(false)}
              onDone={(id, added) => {
                setAdding(false);
                if (added) nav.notify('Added to Teli');
                nav.openDetail(id);
              }} />
          )}
        </Sheet>, document.body)}
    </Screen>
  );
}
