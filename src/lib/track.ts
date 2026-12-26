import { VERSION } from './version';

/**
 * Which parts of Teli get used, sent to Mixpanel: events and their properties are listed in the README,
 * and ios/Teli/Models/Track.swift sends the same ones from the iPhone app. An event says which control
 * was used, never which title, or what you typed or wrote. Events wait in this browser until there's a connection.
 */
const TOKEN = 'a3a8f1d82006ab2963170308b2621e85'; // public: it can only add events
const URL = 'https://api.mixpanel.com/track?ip=0'; // ip=0: no location from the IP address
const KEY = 'teli:events';
const ID_KEY = 'teli:track-id';
const MOST = 400;
const OLDEST = 4.5 * 864e5; // Mixpanel turns away events older than 5 days

type Props = Record<string, string | number | boolean | string[]>;
interface Event { event: string; properties: Props & { $insert_id: string; time: number } }

const uuid = () => crypto.randomUUID?.() ?? `${Date.now().toString(36)}-${Math.random().toString(36).slice(2)}`;
const local = ['localhost', '127.0.0.1', ''].includes(location.hostname);

/** A random ID for this browser, tied to nothing else. */
const person = (() => {
  try {
    const old = localStorage.getItem(ID_KEY);
    if (old) return old;
    const id = uuid();
    localStorage.setItem(ID_KEY, id);
    return id;
  } catch {
    return uuid();
  }
})();

let waiting: Event[] = (() => {
  try {
    const q: unknown = JSON.parse(localStorage.getItem(KEY) ?? '[]');
    return Array.isArray(q) ? q as Event[] : [];
  } catch {
    return [];
  }
})();
const save = () => {
  try {
    localStorage.setItem(KEY, JSON.stringify(waiting));
  } catch {
    /* storage unavailable: they're still in memory */
  }
};

let soon = 0;
let sending = false;

export function track(event: string, props: Props = {}) {
  waiting = [...waiting, {
    event,
    properties: { ...props, token: TOKEN, distinct_id: person, time: Date.now(), $insert_id: uuid(), platform: 'web', app_version: VERSION, test_build: local },
  }].slice(-MOST);
  save();
  if (!soon) soon = window.setTimeout(() => { soon = 0; void flush(); }, 5000);
}

/** A choice in the filters (or a genre's name on the map) was turned on or off. */
export const trackFilter = (section: string, value: string, on = true, from = 'filters') => track('filter', { section, value, on, from });

async function flush() {
  waiting = waiting.filter((e) => e.properties.time > Date.now() - OLDEST);
  if (sending || !waiting.length || !navigator.onLine) return;
  const batch = waiting.slice(0, 50);
  sending = true;
  let ok = false;
  try {
    const body = `data=${encodeURIComponent(JSON.stringify(batch))}`;
    const headers = { 'Content-Type': 'application/x-www-form-urlencoded' };
    ok = (await fetch(URL, { method: 'POST', headers, body, keepalive: body.length < 60000 })).ok;
  } catch {
    /* offline or blocked: try again with the next event */
  }
  sending = false;
  if (!ok) return;
  const sent = new Set(batch.map((e) => e.properties.$insert_id));
  waiting = waiting.filter((e) => !sent.has(e.properties.$insert_id));
  save();
  if (waiting.length) void flush();
}

// Visits. Small things that happen a lot are counted and sent as one event when you leave.
const none = { cards_swiped: 0, ads_seen: 0, map_drags: 0, map_pinches: 0 };
let counts = { ...none };
let opened = 0;

export const count = (what: keyof typeof none) => { counts[what]++; };

/** Starts tracking visits; `about` says how things stand each time one starts. */
export function trackVisits(about: () => Props) {
  const change = () => {
    if (!document.hidden && !opened) {
      opened = Date.now();
      track('app_open', about());
    } else if (document.hidden && opened) {
      track('app_close', { seconds: Math.round((Date.now() - opened) / 1000), ...counts });
      opened = 0;
      counts = { ...none };
      void flush();
    }
  };
  change();
  document.addEventListener('visibilitychange', change);
  return () => document.removeEventListener('visibilitychange', change);
}
