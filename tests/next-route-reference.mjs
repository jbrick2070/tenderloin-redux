// Uncached routing reference for parity checks against the indexed router in core.js.
import { streetDistance, distanceToSegment } from '../browser-next/core.js';
import { EDDY_XZ, godotToMap } from '../browser-next/visits/positions.js';

export const EDDY_WEST = EDDY_XZ.map(([x, z]) => godotToMap(x, z));
export const OPENING_BOUNDS = { left: -300, right: 850, top: -460, bottom: 220 };
export const ROUTE_BOUNDS = { ...OPENING_BOUNDS, left: -2400 };
export const BOUNDS = { left: -2400, right: 850, top: -600, bottom: 280 };         // Eddy north, 145 Leavenworth south
export const WALK_EXTENT = { ...BOUNDS, left: -2980 };                             // Larkin junction - 10 m (power_place.gd:52)
export const VIEW_BOUNDS = { left: -2980, right: 850, top: -800, bottom: 280 };    // camera centre clamp (park ring, Larkin)
export const STREET_CORRIDOR = 60;

// Mirrors power_place.gd admits(): west of the window, only the Eddy approach to Larkin is walkable.
export function eddyDistance(p) {
  let best = Infinity;
  for (let i = 1; i < EDDY_WEST.length; i++) best = Math.min(best, distanceToSegment(p, EDDY_WEST[i - 1], EDDY_WEST[i]));
  return best;
}
export const inside = (p, b) => p.x >= b.left && p.x <= b.right && p.y >= b.top && p.y <= b.bottom;
export function walkable(p, ways) {
  if (inside(p, BOUNDS)) return streetDistance(p, ways) < STREET_CORRIDOR;
  return p.x >= WALK_EXTENT.left && p.x < BOUNDS.left && p.y >= BOUNDS.top && p.y <= BOUNDS.bottom && eddyDistance(p) < STREET_CORRIDOR;
}
export function findPath(start, goal, ways, walk = walkable) {
  if (!walk(goal, ways)) return [];
  const step = 10, key = p => `${p.x},${p.y}`, E = WALK_EXTENT;
  const limit = Math.ceil((E.right - E.left) / step + 1) * Math.ceil((E.bottom - E.top) / step + 1);
  const cells = new Map();
  const passable = p => { const id = key(p); if (!cells.has(id)) cells.set(id, walk(p, ways)); return cells.get(id); };
  const snap = p => ({ x: Math.round(p.x / step) * step, y: Math.round(p.y / step) * step });
  const s = snap(start), g = snap(goal), queue = [s], seen = new Map([[key(s), null]]);
  for (let i = 0; i < queue.length && i < limit; i++) {
    const current = queue[i];
    if (Math.hypot(current.x - g.x, current.y - g.y) < 12) {
      const path = [{ x: goal.x, y: goal.y }]; let cursor = current;
      while (cursor) { path.unshift(cursor); cursor = seen.get(key(cursor)); }
      return path;
    }
    for (const [dx, dy] of [[step, 0], [-step, 0], [0, step], [0, -step]]) {
      const p = { x: current.x + dx, y: current.y + dy };
      if (!seen.has(key(p)) && passable(p)) { seen.set(key(p), current); queue.push(p); }
    }
  }
  return [];
}
