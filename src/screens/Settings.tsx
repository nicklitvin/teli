import { useMemo, useState, type ChangeEvent } from 'react';
import type { MediaType, Rating } from '../types';
import { BY_ID } from '../lib/catalog';
import { VERDICTS, VERDICT_LABEL, countVerdicts, verdictSummary } from '../lib/rating';
import { emptyData, parseBackup, pendingIds, ratedCount, useStore, type Data } from '../lib/store';
import { NOTES, VERSION } from '../lib/version';
import { useNav } from '../nav';
import {
  CheckIcon, ChevronLeft, ChevronRight, DownloadIcon, EyeSlashIcon, RefreshIcon, SparklesIcon, TrashIcon, UploadIcon,
} from '../components/Icons';
import { Cards, Confirm, Empty, Screen, Segmented, TitleRow } from '../components/ui';

type Pending = { kind: 'import'; data: Data; name: string } | { kind: 'reset' };

const plural = (n: number, word: string) => `${n} ${word}${n === 1 ? '' : 's'}`;

const TYPES: { value: MediaType | 'all'; label: string }[] = [
  { value: 'all', label: 'All' },
  { value: 'movie', label: 'Movies' },
  { value: 'tv', label: 'Shows' },
];

const DAY = 864e5;
/**
 * Settings, opened over the Galaxy by the gear: your stats, backups (import and reset ask first),
 * hidden titles, and the version with what's new.
 */
export function Settings({ active, onBack }: { active: boolean; onBack: () => void }) {
  const { data, ratings } = useStore();
  const [hiddenPage, setHiddenPage] = useState(false);
  const [type, setType] = useState<MediaType | 'all'>('all');
  const rated = useMemo(() => [...ratings.values()].filter((r) => type === 'all' || r.type === type), [ratings, type]);
  // What's on your watchlist now, with when you saved it (0 if from before that was kept).
  const saved = useMemo(
    () => data.watchlist.filter((id) => type === 'all' || BY_ID.get(id)?.type === type).map((id) => data.saved[id] ?? 0),
    [data.watchlist, data.saved, type],
  );

  if (hiddenPage) {
    return (
      <Screen title="Not interested" active={active} className="settings-page">
        <HiddenTitles onBack={() => setHiddenPage(false)} />
      </Screen>
    );
  }
  return (
    <Screen title="Settings" active={active} className="settings-page">
      <div className="subpage-head">
        <button className="icon-btn" aria-label="Back to the Galaxy" onClick={onBack}><ChevronLeft size={18} /></button>
        <h2>Settings</h2>
      </div>
      <div className="stats-type"><Segmented value={type} options={TYPES} onChange={setType} /></div>
      <Stats rated={rated} saved={saved} noun={type === 'all' ? 'titles' : type === 'movie' ? 'movies' : 'shows'} />
      <Options onHidden={() => setHiddenPage(true)} />
    </Screen>
  );
}

/** The `n` keys that come up most, with how often. */
function top(keys: string[], n = 3) {
  const m = new Map<string, number>();
  for (const k of keys) m.set(k, (m.get(k) ?? 0) + 1);
  return [...m].sort((a, b) => b[1] - a[1]).slice(0, n);
}

/**
 * Charts of what you've rated: a few big numbers, the
 * good / ok / bad split as a ring, ratings per day over the last 30 days, and top genres and tags as bars.
 */
function Stats({ rated, saved, noun }: { rated: Rating[]; saved: number[]; noun: string }) {
  if (!rated.length && !saved.length) return <div className="stats-panel"><p className="stats-empty">Rate a few {noun} to see your stats.</p></div>;
  const done = rated.filter((r) => !r.pending);
  const n = countVerdicts(done);
  const today = new Date().setHours(0, 0, 0, 0);
  // Index 0 is 29 days ago, 29 is today.
  const days = Array.from({ length: 30 }, () => countVerdicts([]));
  const sum = (d: Record<string, number>) => VERDICTS.reduce((s, v) => s + d[v], 0);
  for (const r of done) {
    const d = 29 - Math.floor((today - new Date(r.at).setHours(0, 0, 0, 0)) / DAY);
    if (d >= 0 && d < 30) days[d][r.verdict]++;
  }
  const recent = days.reduce((s, d) => s + sum(d), 0);
  const peak = Math.max(1, ...days.map(sum));
  const again = done.length ? Math.round((done.filter((r) => r.again).length / done.length) * 100) : 0;
  const genres = top(rated.flatMap((r) => BY_ID.get(r.id)!.genres), 4);
  // The ring: each verdict's share as an arc on a circle 100 long, starting at 12 o'clock.
  let at = 0;
  const arcs = VERDICTS.filter((v) => n[v]).map((v) => {
    const len = (n[v] / Math.max(1, done.length)) * 100;
    const arc = { v, len, at };
    at += len;
    return arc;
  });
  return (
    <div className="stats-panel">
      <div className="stat-tiles">
        <div className="stat"><strong>{rated.length}</strong><span>rated</span></div>
        <div className="stat"><strong>{recent}</strong><span>30 days</span></div>
        <div className="stat"><strong>{again}%</strong><span>rewatch</span></div>
      </div>
      <div className="stat-split">
        <svg className="stat-ring" viewBox="0 0 42 42" role="img" aria-label={verdictSummary(n)}>
          <circle className="ring-track" cx="21" cy="21" r="15.915" />
          {arcs.map((a) => (
            <circle key={a.v} className={`v-${a.v}`} cx="21" cy="21" r="15.915"
              strokeDasharray={`${Math.max(0, a.len - (arcs.length > 1 ? 1.2 : 0))} ${100 - a.len + (arcs.length > 1 ? 1.2 : 0)}`}
              strokeDashoffset={25 - a.at} />
          ))}
          <text x="21" y="21">{done.length ? Math.round((n.good / done.length) * 100) : 0}%</text>
          <text className="ring-sub" x="21" y="27">good</text>
        </svg>
        <div className="stat-legend">
          {VERDICTS.map((v) => (
            <span key={v}><i className={`v-${v}`} />{VERDICT_LABEL[v]}<b>{n[v]}</b></span>
          ))}
        </div>
      </div>
      <figure className="stat-chart">
        <figcaption>Last 30 days</figcaption>
        <div className="stat-days" role="img" aria-label={`${recent} rated in the last 30 days`}>
          {days.map((d, i) => (
            <span key={i} className="stat-day">
              {VERDICTS.filter((v) => d[v]).map((v) => <i key={v} className={`v-${v}`} style={{ height: `${(d[v] / peak) * 100}%` }} />)}
            </span>
          ))}
        </div>
      </figure>
      <figure className="stat-chart">
        <figcaption>Genres</figcaption>
        <Bars rows={genres.map(([g, k]) => [g, k])} />
      </figure>
      <Watchlist rated={done} saved={saved} />
    </div>
  );
}

/**
 * How much you bookmark and how much of it you get round to: everything you've saved (still
 * waiting, or rated since) as one bar, with the watched part filled in.
 */
function Watchlist({ rated, saved }: { rated: Rating[]; saved: number[] }) {
  const watched = rated.filter((r) => r.fromList !== undefined);
  const total = watched.length + saved.length;
  if (!total) return null;
  const since = Date.now() - 30 * DAY;
  const savedLately = saved.filter((at) => at >= since).length + watched.filter((r) => r.fromList! >= since).length;
  const watchedLately = watched.filter((r) => r.at >= since).length;
  const waits = watched.filter((r) => r.fromList! > 0).map((r) => (r.at - r.fromList!) / DAY);
  const wait = waits.length ? Math.round(waits.reduce((a, b) => a + b, 0) / waits.length) : null;
  const pct = Math.round((watched.length / total) * 100);
  return (
    <figure className="stat-chart">
      <figcaption>Watchlist</figcaption>
      <div className="stat-funnel" role="img" aria-label={`${total} saved, ${watched.length} watched (${pct}%)`}>
        <span className="funnel-bar"><b style={{ width: `${pct}%` }} /></span>
        <strong>{pct}%</strong>
      </div>
      <div className="stat-minis">
        <span><b>{total}</b>saved</span>
        <span><b>{watched.length}</b>watched</span>
        <span><b>{saved.length}</b>waiting</span>
        {wait !== null && <span><b>{wait}d</b>to watch</span>}
      </div>
      <div className="stat-minis lately">
        <span><b>+{savedLately}</b>saved, 30 days</span>
        <span><b>{watchedLately}</b>watched, 30 days</span>
      </div>
    </figure>
  );
}

/** A small horizontal bar chart, longest bar first. */
function Bars({ rows }: { rows: [string, number][] }) {
  const most = Math.max(1, ...rows.map(([, k]) => k));
  return (
    <div className="stat-bars">
      {rows.map(([label, k]) => (
        <div key={label} className="stat-row">
          <span>{label}</span>
          <i><b style={{ width: `${(k / most) * 100}%` }} /></i>
          <small>{k}</small>
        </div>
      ))}
    </div>
  );
}

/** Titles you marked "Not interested", on a page of their own, each with a way back into your picks. */
function HiddenTitles({ onBack }: { onBack: () => void }) {
  const { data, toggleDismissed } = useStore();
  const hidden = [...data.dismissed].reverse().map((id) => BY_ID.get(id)).filter((t) => !!t);
  return (
    <>
      <div className="subpage-head">
        <button className="icon-btn" onClick={onBack} aria-label="Back to settings"><ChevronLeft size={18} /></button>
        <div>
          <h2>Not interested</h2>
          <p>{hidden.length ? `${plural(hidden.length, 'title')} kept out of your picks` : 'Nothing hidden'}</p>
        </div>
      </div>
      {hidden.length ? (
        <Cards>
          {hidden.map((t) => (
            <TitleRow key={t.id} t={t}
              actions={<button className="secondary-btn small glass" onClick={() => toggleDismissed(t.id)}>Show again</button>} />
          ))}
        </Cards>
      ) : (
        <Empty icon={<EyeSlashIcon size={30} />} title="Nothing hidden" body="Titles you mark “Not interested” land here." />
      )}
    </>
  );
}

/** Everything under the stats. */
function Options({ onHidden }: { onHidden: () => void }) {
  const { data, replace } = useStore();
  const nav = useNav();
  const toReview = pendingIds(data).length;
  const [pending, setPending] = useState<Pending | null>(null);
  const hiddenCount = data.dismissed.length;
  const [note, setNote] = useState<{ text: string; error?: boolean } | null>(null);

  const exportData = () => {
    const blob = new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = `teli-backup-${new Date().toISOString().slice(0, 10)}.json`;
    document.body.append(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(a.href), 1000);
    setNote({ text: `Saved ${a.download}` });
  };

  const pickFile = async (e: ChangeEvent<HTMLInputElement>) => {
    const f = e.target.files?.[0];
    e.target.value = '';
    if (!f) return;
    setPending(null);
    try {
      const d = parseBackup(await f.text());
      setPending({ kind: 'import', data: d, name: f.name });
      setNote(null);
    } catch {
      setNote({ text: `“${f.name}” isn't a Teli backup. Use a file saved with Export backup.`, error: true });
    }
  };

  const confirm = () => {
    if (!pending) return;
    if (pending.kind === 'import') {
      replace(pending.data);
      setNote({ text: `Imported ${plural(ratedCount(pending.data), 'rating')} and ${plural(pending.data.watchlist.length, 'watchlist title')}.` });
    } else {
      replace(emptyData());
      setNote({ text: 'Everything was erased.' });
    }
    setPending(null);
  };

  return (
    <div className="settings-panel">
      <p className="panel-label">Your data</p>
      <div className="list settings">
        {toReview > 0 && (
          <button className="setting" onClick={() => nav.openReview()}>
            <RefreshIcon size={18} />
            <span><strong>{plural(toReview, 'title')} to review</strong><small>Carried over from the old rankings</small></span>
            <ChevronRight size={16} className="setting-go" />
          </button>
        )}
        <button className="setting" onClick={exportData}>
          <DownloadIcon size={18} />
          <span><strong>Export backup</strong><small>Download your ratings and watchlist</small></span>
        </button>
        <label className="setting">
          <UploadIcon size={18} />
          <span><strong>Import backup</strong><small>Replace everything here with a backup file</small></span>
          <input type="file" className="visually-hidden" onChange={pickFile} />
        </label>
        <button className="setting" onClick={onHidden}>
          <EyeSlashIcon size={18} />
          <span><strong>Not interested</strong><small>{hiddenCount ? plural(hiddenCount, 'hidden title') : 'Nothing hidden'}</small></span>
          <ChevronRight size={16} className="setting-go" />
        </button>
        <button className="setting danger" onClick={() => { setPending({ kind: 'reset' }); setNote(null); }}>
          <TrashIcon size={18} />
          <span><strong>Reset everything</strong><small>Erase all ratings, notes, watchlist and hidden titles</small></span>
        </button>
      </div>
      {note && (
        <p className={`note ${note.error ? 'error' : ''}`} role="status">
          {!note.error && <CheckIcon size={15} />} {note.text}
        </p>
      )}

      <p className="panel-label">About</p>
      <About />

      {pending?.kind === 'import' && (
        <Confirm title="Import this backup?" confirm="Import" onConfirm={confirm} onCancel={() => setPending(null)}
          body={<>Your {plural(ratedCount(data), 'rating')} here will be replaced with {plural(ratedCount(pending.data), 'rating')} and {plural(pending.data.watchlist.length, 'watchlist title')} from <b>{pending.name}</b>.</>} />
      )}
      {pending?.kind === 'reset' && (
        <Confirm title="Reset everything?" confirm="Erase all" danger onConfirm={confirm} onCancel={() => setPending(null)}
          body={<>This erases {[
            ratedCount(data) && plural(ratedCount(data), 'rating'),
            data.watchlist.length && plural(data.watchlist.length, 'watchlist title'),
            hiddenCount && plural(hiddenCount, 'hidden title'),
          ].filter(Boolean).join(', ').replace(/, ([^,]*)$/, ' and $1')} from this device. <b>It can’t be undone.</b> Export a backup first if you might want them back.</>} />
      )}
    </div>
  );
}

/** The version, and what changed in each release (the latest open). */
function About() {
  const day = (d: string, long?: boolean) =>
    new Date(`${d}T12:00`).toLocaleDateString(undefined, long ? { month: 'long', day: 'numeric', year: 'numeric' } : { month: 'short', day: 'numeric' });
  return (
    <div className="list settings about">
      <div className="setting static">
        <SparklesIcon size={18} />
        <span><strong>Teli {VERSION}</strong><small>Updated {day(NOTES[0].date, true)}</small></span>
      </div>
      {NOTES.map((n, i) => (
        <details key={n.version} className="patch" open={i === 0}>
          <summary>
            <strong>{i === 0 ? 'What’s new' : n.version}</strong>
            <small>{i === 0 ? n.version : day(n.date)}</small>
            <ChevronRight size={15} className="patch-caret" />
          </summary>
          <ul>{n.items.map((x) => <li key={x}>{x}</li>)}</ul>
        </details>
      ))}
    </div>
  );
}
