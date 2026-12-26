import { useMemo, useState, type ChangeEvent } from 'react';
import type { Rating } from '../types';
import { BY_ID, metaLine } from '../lib/catalog';
import { VERDICTS, VERDICT_LABEL, countVerdicts, verdictSummary } from '../lib/rating';
import { emptyData, parseBackup, pendingIds, ratedCount, useStore, type Data } from '../lib/store';
import { track } from '../lib/track';
import { NOTES, VERSION } from '../lib/version';
import { useNav } from '../nav';
import {
  ChartIcon, CheckIcon, ChevronLeft, ChevronRight, DownloadIcon, EyeSlashIcon, HelpIcon, LockIcon, RefreshIcon, SparklesIcon, TrashIcon, UploadIcon,
} from '../components/Icons';
import { Poster } from '../components/Poster';
import { Cards, Confirm, Empty, Screen } from '../components/ui';

type Pending = { kind: 'import'; data: Data; name: string } | { kind: 'reset' };

const plural = (n: number, word: string) => `${n} ${word}${n === 1 ? '' : 's'}`;

const DAY = 864e5;
/**
 * Settings, opened over the Galaxy by the gear: your stats and hidden titles (each on a page of its
 * own), backups (import and reset ask first), the guide, and the version with what's new.
 */
export function Settings({ active, onBack }: { active: boolean; onBack: () => void }) {
  const { ratings } = useStore();
  const [page, setPage] = useState<'stats' | 'hidden' | null>(null);
  const rated = useMemo(() => [...ratings.values()], [ratings]);

  if (page === 'stats') {
    return (
      <Screen key="stats" title="Your stats" active={active} className="settings-page">
        <div className="subpage-head">
          <button className="icon-btn" onClick={() => setPage(null)} aria-label="Back to settings"><ChevronLeft size={18} /></button>
          <h2>Your stats</h2>
        </div>
        {rated.length ? <Stats rated={rated} /> : <Empty icon={<ChartIcon size={30} />} title="No stats yet" body="Rate a few titles to see your stats." />}
      </Screen>
    );
  }
  if (page === 'hidden') {
    return (
      <Screen key="hidden" title="Not interested" active={active} className="settings-page">
        <HiddenTitles onBack={() => setPage(null)} />
      </Screen>
    );
  }
  return (
    <Screen title="Settings" active={active} className="settings-page">
      <div className="subpage-head">
        <button className="icon-btn" aria-label="Back to the Galaxy" onClick={onBack}><ChevronLeft size={18} /></button>
        <h2>Settings</h2>
      </div>
      <Options rated={rated.length}
        onStats={() => { setPage('stats'); track('stats_open'); }}
        onHidden={() => { setPage('hidden'); track('hidden_titles_open'); }} />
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
function Stats({ rated }: { rated: Rating[] }) {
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
    </div>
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
  const nav = useNav();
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
            <div key={t.id} className="sky-card title-card">
              <button className="sky-card-main" onClick={() => nav.openDetail(t.id)} aria-label={`${t.title}: details`}><Poster t={t} size="md" /></button>
              <div className="title-card-side">
                <button className="sky-card-text" onClick={() => nav.openDetail(t.id)}>
                  <strong>{t.title}</strong>
                  <small>{metaLine(t)}</small>
                </button>
                <div className="sky-card-actions">
                  <button className="secondary-btn small" onClick={() => { toggleDismissed(t.id); track('hide', { on: false, from: 'settings' }); }}>Show again</button>
                </div>
              </div>
            </div>
          ))}
        </Cards>
      ) : (
        <Empty icon={<EyeSlashIcon size={30} />} title="Nothing hidden" body="Titles you mark “Not interested” land here." />
      )}
    </>
  );
}

/** Your data, and about. */
function Options({ rated, onStats, onHidden }: { rated: number; onStats: () => void; onHidden: () => void }) {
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
    track('backup_export');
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
      track('backup_import');
      setNote({ text: `Imported ${plural(ratedCount(pending.data), 'rating')} and ${plural(pending.data.watchlist.length, 'watchlist title')}.` });
    } else {
      replace(emptyData());
      track('reset_everything');
      setNote({ text: 'Everything was erased.' });
    }
    setPending(null);
  };

  return (
    <div className="settings-panel">
      <p className="panel-label">Your data</p>
      <div className="list settings">
        <button className="setting" onClick={onStats}>
          <ChartIcon size={18} />
          <span><strong>Your stats</strong><small>{rated ? `${plural(rated, 'title')} rated` : 'Nothing rated yet'}</small></span>
          <ChevronRight size={16} className="setting-go" />
        </button>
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

/** The version, the guide, and what changed in this release, with earlier ones folded away. */
function About() {
  const nav = useNav();
  const day = (d: string, long?: boolean) =>
    new Date(`${d}T12:00`).toLocaleDateString(undefined, long ? { month: 'long', day: 'numeric', year: 'numeric' } : { month: 'short', day: 'numeric' });
  return (
    <div className="list settings about">
      <div className="setting static">
        <SparklesIcon size={18} />
        <span><strong>Teli {VERSION}</strong><small>Updated {day(NOTES[0].date, true)}</small></span>
      </div>
      <button className="setting" onClick={() => { nav.openGuide(); track('guide_open', { from: 'settings' }); }}>
        <HelpIcon size={18} />
        <span><strong>How Teli works</strong><small>The one-page guide</small></span>
        <ChevronRight size={16} className="setting-go" />
      </button>
      <a className="setting" href="/privacy.html" target="_blank" rel="noopener">
        <LockIcon size={18} />
        <span><strong>Privacy policy</strong><small>Your ratings stay on this device</small></span>
        <ChevronRight size={16} className="setting-go" />
      </a>
      <Patch title="What’s new" aside={VERSION} items={NOTES[0].items} open />
      <details className="patch" onToggle={(e) => { if (e.target === e.currentTarget && e.currentTarget.open) track('earlier_updates_open'); }}>
        <summary><strong>Earlier updates</strong><small /><ChevronRight size={15} className="patch-caret" /></summary>
        <div className="patches">
          {NOTES.slice(1).map((n) => <Patch key={n.version} title={n.version} aside={day(n.date)} items={n.items} />)}
        </div>
      </details>
    </div>
  );
}

function Patch({ title, aside, items, open }: { title: string; aside: string; items: string[]; open?: boolean }) {
  return (
    <details className="patch" open={open}>
      <summary><strong>{title}</strong><small>{aside}</small><ChevronRight size={15} className="patch-caret" /></summary>
      <ul>{items.map((x) => <li key={x}>{x}</li>)}</ul>
    </details>
  );
}
