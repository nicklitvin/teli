import { useEffect, useRef, type ReactNode, type Ref } from 'react';
import { createPortal } from 'react-dom';
import type { Title } from '../types';
import { metaLine } from '../lib/catalog';
import { useStore } from '../lib/store';
import { useNav } from '../nav';
import { Poster, VerdictBadge } from './Poster';

/**
 * A page's scroll container. There's no top bar: content starts under the status bar.
 */
export function Screen({ title, active, children, className = '', scrollRef, onScroll }: {
  /** Read out by screen readers only. */
  title: string;
  active: boolean;
  children: ReactNode;
  className?: string;
  scrollRef?: Ref<HTMLDivElement>;
  onScroll?: (el: HTMLDivElement) => void;
}) {
  return (
    <div className={`screen ${className}`} hidden={!active} ref={scrollRef} onScroll={(e) => onScroll?.(e.currentTarget)}>
      <h1 className="visually-hidden">{title}</h1>
      {children}
    </div>
  );
}

export function Segmented<T extends string>({ value, options, onChange }: {
  value: T;
  options: { value: T; label: string }[];
  onChange: (v: T) => void;
}) {
  const i = Math.max(0, options.findIndex((o) => o.value === value));
  return (
    <div className="segmented" role="tablist" style={{ ['--n' as string]: options.length, ['--i' as string]: i }}>
      <span className="segmented-thumb" />
      {options.map((o) => (
        <button key={o.value} role="tab" aria-selected={o.value === value}
          className={o.value === value ? 'on' : ''} onClick={() => onChange(o.value)}>
          {o.label}
        </button>
      ))}
    </div>
  );
}

/** A choice in the filters: an icon (in `color`, if given), its name and maybe a hint, outlined in white while it's on. */
export function Tile({ icon, color, label, hint, on, onClick, radio }: {
  icon: ReactNode;
  color?: string;
  label: string;
  hint?: string;
  on: boolean;
  onClick: () => void;
  /** One of a set where only one can be on. */
  radio?: boolean;
}) {
  return (
    <button className={`tile ${on ? 'on' : ''}`} onClick={onClick} style={color ? { ['--c' as string]: color } : undefined}
      {...(radio ? { role: 'radio', 'aria-checked': on } : { 'aria-pressed': on })}>
      {icon}<strong>{label}</strong>{hint && <small>{hint}</small>}
    </button>
  );
}

export function SectionHeader({ title, subtitle, action }: { title: string; subtitle?: string; action?: ReactNode }) {
  return (
    <div className="section-header">
      <div>
        <h2>{title}</h2>
        {subtitle && <p>{subtitle}</p>}
      </div>
      {action}
    </div>
  );
}

/**
 * A title as a wide image card: the art fills it and the name, a line of detail and your verdict
 * sit over the bottom. `accessory` replaces the verdict; `actions` are buttons in the top corner.
 */
export function TitleRow({ t, detail, accessory, actions, readOnly }: {
  t: Title;
  detail?: ReactNode;
  accessory?: ReactNode;
  actions?: ReactNode;
  /** Not a link to the title page (e.g. inside a sheet). */
  readOnly?: boolean;
}) {
  const { ratings } = useStore();
  const nav = useNav();
  const r = ratings.get(t.id);
  const tag = accessory ?? (r ? <VerdictBadge rating={r} size="lg" /> : null);
  return (
    <div className="tcard">
      <Poster t={t} size="fill" cover />
      {!readOnly && <button className="tcard-hit" onClick={() => nav.openDetail(t.id)} aria-label={`${t.title}, ${t.year}`} />}
      {actions && <span className="tcard-actions">{actions}</span>}
      <span className="tcard-info">
        <span className="tcard-text">
          <span className="tcard-title">{t.title}</span>
          <span className="tcard-sub">{detail ?? metaLine(t)}</span>
        </span>
        {tag && <span className="tcard-tag">{tag}</span>}
      </span>
    </div>
  );
}

/** A grid of title cards: one column on phones, two on wider screens. */
export function Cards({ children }: { children: ReactNode }) {
  return <div className="cards">{children}</div>;
}

export function PosterCard({ t, size = 'md', caption, onOpen }: { t: Title; size?: 'md' | 'lg'; caption?: ReactNode; onOpen?: () => void }) {
  const { ratings } = useStore();
  const nav = useNav();
  return (
    <button className={`card card-${size}`} onClick={() => { nav.openDetail(t.id); onOpen?.(); }}>
      <Poster t={t} size={size} rating={ratings.get(t.id)} />
      <span className="card-title">{t.title}</span>
      <span className="card-sub">{caption ?? `${t.year} · ${t.type === 'movie' ? 'Movie' : 'TV'}`}</span>
    </button>
  );
}

export function Shelf({ children }: { children: ReactNode }) {
  return <div className="shelf">{children}</div>;
}

/**
 * A centred dialog that asks before doing something (Cancel is focused first, Escape or tapping
 * outside cancels). Drawn over everything.
 */
export function Confirm({ title, body, confirm, danger, onConfirm, onCancel }: {
  title: string;
  body: ReactNode;
  confirm: string;
  danger?: boolean;
  onConfirm: () => void;
  onCancel: () => void;
}) {
  const cancel = useRef<HTMLButtonElement>(null);
  useEffect(() => {
    const back = document.activeElement as HTMLElement | null;
    cancel.current?.focus();
    const onKey = (e: KeyboardEvent) => e.key === 'Escape' && onCancel();
    window.addEventListener('keydown', onKey);
    return () => {
      window.removeEventListener('keydown', onKey);
      back?.focus?.();
    };
  }, [onCancel]);
  return createPortal(
    <div className="modal-root">
      <div className="modal-backdrop" onClick={onCancel} />
      <div className={`modal ${danger ? 'danger' : ''}`} role="alertdialog" aria-modal="true" aria-labelledby="modal-title" aria-describedby="modal-body">
        <h2 id="modal-title">{title}</h2>
        <div id="modal-body" className="modal-body">{body}</div>
        <div className="modal-actions">
          <button ref={cancel} className="secondary-btn" onClick={onCancel}>Cancel</button>
          <button className={danger ? 'danger-btn' : 'primary-btn'} onClick={onConfirm}>{confirm}</button>
        </div>
      </div>
    </div>,
    document.body,
  );
}

export function Empty({ icon, title, body, action }: { icon: ReactNode; title: string; body: string; action?: ReactNode }) {
  return (
    <div className="empty">
      <div className="empty-icon">{icon}</div>
      <h3>{title}</h3>
      <p>{body}</p>
      {action}
    </div>
  );
}
