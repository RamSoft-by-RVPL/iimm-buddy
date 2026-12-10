// How often each screen of the app is opened: totals only.
//
//   POST /api/usage {d: 'YYYY-MM-DD', screens: {today: 5, register: 2}}
//                     a phone, once for each day that is over: for every
//                     screen it opened that day, one more phone and that
//                     many more opens. Nothing in the request or in the
//                     table says which phone it was.
//   GET  /api/usage   admin: the totals of the last 30 days
//
// The app sends this apart from its diagnostic log, which carries the
// student's name; this carries none, so the two cannot be joined.

const { sql, isAdmin } = require('../lib/db');

const DAY = /^\d{4}-\d{2}-\d{2}$/;
// Keep in step with countedScreens in app/lib/usage.dart.
const SCREENS = ['today', 'register', 'timetable', 'leave', 'moodle', 'menu', 'exams',
  'friends', 'inbox', 'absences', 'moodle_course', 'post', 'settings', 'look'];
const MOST_OPENS = 500;   // from one phone, for one screen, in one day

// The table makes itself the first time it is needed (the same statement is
// in lib/schema.sql), so this endpoint does not wait for lib/setup.js.
let ready;
const table = () => (ready ||= sql`
  CREATE TABLE IF NOT EXISTS usage (
    d      date NOT NULL,
    screen text NOT NULL,
    phones integer NOT NULL DEFAULT 0,
    opens  integer NOT NULL DEFAULT 0,
    PRIMARY KEY (d, screen)
  )`.catch((e) => { ready = null; throw e; }));

module.exports = async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  await table();

  if (req.method === 'GET') {
    if (!isAdmin(req)) return res.status(401).json({ error: 'not allowed' });
    const rows = await sql`
      SELECT to_char(d, 'YYYY-MM-DD') AS d, screen, phones, opens FROM usage
      WHERE d >= (now() AT TIME ZONE 'Asia/Kolkata')::date - 30
      ORDER BY d DESC, screen`;
    return res.status(200).json({ usage: rows, screens: SCREENS });
  }

  if (req.method === 'POST') {
    const b = req.body || {};
    const d = String(b.d || '');
    const given = b.screens && typeof b.screens === 'object' && !Array.isArray(b.screens) ? b.screens : null;
    if (!DAY.test(d) || !given) return res.status(400).json({ error: 'bad usage' });
    // Only a day that is over, and not an old one.
    const [{ ok }] = await sql`
      SELECT (${d}::date < (now() AT TIME ZONE 'Asia/Kolkata')::date
        AND ${d}::date >= (now() AT TIME ZONE 'Asia/Kolkata')::date - 8) AS ok`;
    if (!ok) return res.status(400).json({ error: 'That day cannot be counted.' });
    for (const screen of SCREENS) {
      const n = Math.floor(Number(given[screen]));
      if (!Number.isFinite(n) || n < 1) continue;
      const opens = Math.min(n, MOST_OPENS);
      await sql`
        INSERT INTO usage (d, screen, phones, opens) VALUES (${d}, ${screen}, 1, ${opens})
        ON CONFLICT (d, screen) DO UPDATE SET phones = usage.phones + 1, opens = usage.opens + EXCLUDED.opens`;
    }
    await sql`DELETE FROM usage WHERE d < now()::date - 400`;
    return res.status(200).json({ ok: true });
  }

  res.setHeader('Allow', 'GET, POST');
  return res.status(405).json({ error: 'method not allowed' });
};
