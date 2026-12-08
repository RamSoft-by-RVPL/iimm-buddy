// Ideas and problems students send: from the form at /ideas, and later from
// a box in the app's Settings.
//
//   POST   /api/ideas {text, area, name, user}
//                     anyone: text up to 1000 letters; area is one of AREAS;
//                     name (optional, may be a roll number); user (optional)
//                     the phone's install id when sent from the app
//   GET    /api/ideas                 admin: the newest 300
//   POST   /api/ideas {action:'done', id, done}   admin: tick one off
//   DELETE /api/ideas?id=12           admin

const crypto = require('crypto');
const { sql, isAdmin, text } = require('../lib/db');

const USER = /^[0-9a-f]{16}$/;
const AREAS = ['New feature', 'Attendance', 'Timetable', 'Moodle', 'Mess', 'Design', 'Notifications', 'Something broken', 'Other'];
const PER_SENDER_DAY = 10;   // from one phone or one address
const ALL_DAY = 300;         // from everyone together

let ready;
const table = () => (ready ||= sql`
  CREATE TABLE IF NOT EXISTS ideas (
    id      bigserial PRIMARY KEY,
    body    text NOT NULL,
    area    text NOT NULL DEFAULT '',
    name    text NOT NULL DEFAULT '',
    user_id text NOT NULL DEFAULT '',
    sender  text NOT NULL DEFAULT '',
    done    boolean NOT NULL DEFAULT false,
    created timestamptz NOT NULL DEFAULT now()
  )`.catch((e) => { ready = null; throw e; }));

// Who sent it, for the daily limit only: the install id, or a hash of the
// address Cloudflare saw (never the address itself).
function senderOf(req, user) {
  if (user) return 'u:' + user;
  const ip = String(req.headers['cf-connecting-ip'] || '');
  if (!ip) return '';
  return 'ip:' + crypto.createHash('sha256').update('ideas:' + (process.env.ADMIN_KEY || '') + ip).digest('hex').slice(0, 16);
}

module.exports = async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  await table();
  const b = req.body || {};

  if (req.method === 'POST' && !b.action) {
    if (b.website) return res.status(200).json({ ok: true });   // a bot filled the hidden field
    const body = String(typeof b.text === 'string' ? b.text : '').replace(/\r/g, '').replace(/[\u0000-\u0009\u000b-\u001f]+/g, ' ').trim().slice(0, 1000);
    if (body.length < 3) return res.status(400).json({ error: 'Write your idea first.' });
    const area = AREAS.includes(b.area) ? b.area : '';
    const name = text(b.name, 60);
    const user = USER.test(String(b.user || '')) ? String(b.user) : '';
    const sender = senderOf(req, user);
    const [{ n_all: all, mine }] = await sql`
      SELECT count(*)::int AS n_all,
        count(*) FILTER (WHERE sender <> '' AND sender = ${sender})::int AS mine
      FROM ideas WHERE created > now() - interval '1 day'`;
    if (all >= ALL_DAY || mine >= PER_SENDER_DAY) {
      return res.status(429).json({ error: 'That is a lot of ideas for one day. Send more tomorrow.' });
    }
    await sql`INSERT INTO ideas (body, area, name, user_id, sender) VALUES (${body}, ${area}, ${name}, ${user}, ${sender})`;
    return res.status(200).json({ ok: true });
  }

  if (!isAdmin(req)) return res.status(401).json({ error: 'not allowed' });

  if (req.method === 'GET') {
    const ideas = await sql`
      SELECT i.id, i.body, i.area, i.name, i.user_id, i.done, i.created,
        u.name AS user_name, u.roll AS user_roll
      FROM ideas i LEFT JOIN users u ON u.id = i.user_id AND i.user_id <> ''
      ORDER BY i.created DESC LIMIT 300`;
    return res.status(200).json({ ideas: ideas.map((i) => ({ ...i, id: Number(i.id) })), areas: AREAS });
  }
  if (req.method === 'POST' && b.action === 'done') {
    const id = Number(b.id);
    if (!Number.isInteger(id)) return res.status(400).json({ error: 'bad id' });
    await sql`UPDATE ideas SET done = ${b.done !== false} WHERE id = ${id}`;
    return res.status(200).json({ ok: true });
  }
  if (req.method === 'DELETE') {
    const id = Number(req.query.id);
    if (!Number.isInteger(id)) return res.status(400).json({ error: 'bad id' });
    await sql`DELETE FROM ideas WHERE id = ${id}`;
    return res.status(200).json({ ok: true });
  }
  return res.status(405).json({ error: 'method not allowed' });
};
