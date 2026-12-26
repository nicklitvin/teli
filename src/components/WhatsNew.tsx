import type { NOTES } from '../lib/version';

/** What's new, shown once after an update. Keep in step with ios/Teli/Views/UpdateViews.swift. */
export function WhatsNew({ notes, onClose }: { notes: typeof NOTES; onClose: () => void }) {
  return (
    <div className="guide">
      <div className="guide-body whats-new">
        <h2>What’s new</h2>
        <p>Version {notes[0]?.version}</p>
        {notes.map((n) => (
          <section key={n.version}>
            {notes.length > 1 && <h3>{n.version}</h3>}
            <ul>{n.items.map((i) => <li key={i}>{i}</li>)}</ul>
          </section>
        ))}
      </div>
      <footer className="filters-foot"><button onClick={onClose}>Continue</button></footer>
    </div>
  );
}
