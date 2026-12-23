/** A view of the map: its centre and how many screen pixels one map unit takes. */
export interface View { x: number; y: number; s: number }
/** The way between two views: `at(0)` is the start, `at(1)` the end; `length` is how far it feels. */
export interface Path { at(k: number): View; length: number }

const RHO = 1.3; // how far a flight pulls back; higher climbs more

/**
 * The smooth way to fly between two spots (van Wijk & Nuij, "Smooth and efficient zooming and
 * panning"): pull back just far enough to see where you're going, cross, and drop back in, at a
 * speed that looks constant. `width` is the screen's width in pixels.
 */
export function flight(a: View, b: View, width: number): Path {
  const wa = width / a.s;
  const wb = width / b.s;
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  const d = Math.hypot(dx, dy);
  // Hardly any distance to cross: just zoom.
  if (d < Math.min(wa, wb) * 1e-3) {
    const S = Math.log(wb / wa) / RHO;
    return { length: Math.abs(S), at: (k) => ({ x: a.x + dx * k, y: a.y + dy * k, s: width / (wa * Math.exp(RHO * S * k)) }) };
  }
  const r2 = RHO * RHO;
  const b0 = (wb * wb - wa * wa + r2 * r2 * d * d) / (2 * wa * r2 * d);
  const b1 = (wb * wb - wa * wa - r2 * r2 * d * d) / (2 * wb * r2 * d);
  const r0 = -Math.asinh(b0);
  const S = (-Math.asinh(b1) - r0) / RHO;
  return {
    length: S,
    at(k) {
      if (k <= 0) return a;
      if (k >= 1) return b;
      const r = RHO * S * k + r0;
      const u = (wa / (r2 * d)) * (Math.cosh(r0) * Math.tanh(r) - Math.sinh(r0));
      return { x: a.x + dx * u, y: a.y + dy * u, s: (width * Math.cosh(r)) / (wa * Math.cosh(r0)) };
    },
  };
}
