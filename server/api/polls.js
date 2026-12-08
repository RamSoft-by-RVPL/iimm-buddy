// Quick polls: "Shift Friday's class to Saturday?", "Rate today's dinner".
//
//   GET    /api/polls?batch=bs-2026-2030&user=<install id>&v=2
//                     anyone: polls of the last two weeks for that batch or
//                     everyone, with this phone's answers, and the votes so
//                     far when the poll shows them (see `results` below)
//   POST   /api/polls {action:'vote', poll, user, choice | picks, v}
//                     a phone that uses the app votes (again, while open);
//                     picks = [answer numbers] for a poll that allows several
//   POST   /api/polls {action:'create', question, options, hours, batch,
//                      results, multi, users, quiet}
//                     admin, or a role holder (header X-Role) for the people
//                     their role covers; also sends a notification.
//                     results: 'live' (everyone sees the votes as they come),
//                       'after' (shown when the poll closes), 'hidden' (only
//                       its maker and the admin see them)
//                     multi: true lets people pick more than one answer
//                     users (admin only): install ids, for a poll only those
//                     phones see (a preview on the admin's own phone);
//                     quiet: true (admin only) sends no notification
//   POST   /api/polls {action:'results', poll, results}  its maker or the
//                     admin: change who sees the votes, at any time
//   POST   /api/polls {action:'close', poll}    its maker or the admin
//   DELETE /api/polls?id=12                     its maker or the admin
//   GET    /api/polls?all=1                     admin: every poll, with votes
//
// Apps before v=2 know only single-answer polls with the votes always shown,
// so they are not sent the polls they would show wrongly.

const { sql, isAdmin, sessionUser, text } = require('../lib/db');
const { pushNotice, pushTakeBack } = require('../lib/push');
const { roleOf } = require('../lib/roles');

const BATCH = /^[a-z0-9-]{2,40}$/;
const USER = /^[0-9a-f]{16}$/;
const RESULTS = ['live', 'after', 'hidden'];

let ready;
// The new columns make themselves (the same statements are in lib/schema.sql).
const columns = () => (ready ||= (async () => {
  await sql`ALTER TABLE polls ADD COLUMN IF NOT EXISTS results text NOT NULL DEFAULT 'live'`;
  await sql`ALTER TABLE polls ADD COLUMN IF NOT EXISTS multi boolean NOT NULL DEFAULT false`;
  // A vote with several answers keeps them here; one answer stays in choice.
  await sql`ALTER TABLE poll_votes ADD COLUMN IF NOT EXISTS picks smallint[]`;
})().catch((e) => { ready = null; throw e; }));

/** Whether people who are not its maker or the admin see the votes now. */
const shows = (p) => p.results === 'live' || (p.results === 'after' && p.ended);

async function listFor(batch, user, v2) {
  const polls = await sql`
    SELECT p.id, p.batch, p.question, p.options, p.sent_by, p.created, p.closes, p.closed,
      p.results, p.multi, (p.closed OR p.closes <= now()) AS ended,
      COALESCE((SELECT json_agg(json_build_object('c', v.c, 'n', v.n)) FROM
        (SELECT c, count(*)::int AS n FROM poll_votes pv,
           unnest(COALESCE(pv.picks, ARRAY[pv.choice]::smallint[])) AS c
         WHERE pv.poll_id = p.id GROUP BY c) v), '[]') AS counts,
      (SELECT count(*)::int FROM poll_votes WHERE poll_id = p.id) AS voters,
      (SELECT COALESCE(picks, ARRAY[choice]::smallint[]) FROM poll_votes
         WHERE poll_id = p.id AND user_id = ${user}) AS mine
    FROM polls p
    WHERE (p.batch = '' OR p.batch = ${batch}) AND p.created > now() - interval '14 days'
      AND (cardinality(p.users) = 0 OR ${user} = ANY(p.users))
    ORDER BY p.created DESC LIMIT 20`;
  return polls
    .filter((p) => v2 || (!p.multi && shows(p)))
    .map((p) => shape(p, false, v2));
}

function shape(p, all, v2) {
  const votes = p.options.map(() => 0);
  for (const x of p.counts || []) if (x.c >= 0 && x.c < votes.length) votes[x.c] = x.n;
  const show = all || shows(p);
  const mine = Array.isArray(p.mine) ? p.mine.map(Number) : [];
  const out = {
    id: Number(p.id), batch: p.batch, question: p.question, options: p.options,
    from: p.sent_by, created: p.created, closes: p.closes, open: !p.ended,
    votes: show ? votes : null, total: show ? votes.reduce((a, b) => a + b, 0) : null,
    mine: mine.length ? mine[0] : null,
  };
  if (v2 || all) Object.assign(out, { results: p.results, multi: p.multi, voters: p.voters, picks: mine });
  if (all) out.users = p.users || [];
  return out;
}

module.exports = async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  await columns();
  const b = req.body || {};

  if (req.method === 'GET') {
    const batch = String(req.query.batch || '').toLowerCase();
    if (batch && !BATCH.test(batch)) return res.status(400).json({ error: 'bad batch' });
    const user = String(req.query.user || '');
    if (user && !USER.test(user)) return res.status(400).json({ error: 'bad user' });
    if (isAdmin(req) && req.query.all) {
      const rows = await sql`
        SELECT p.*, (p.closed OR p.closes <= now()) AS ended,
          COALESCE((SELECT json_agg(json_build_object('c', v.c, 'n', v.n)) FROM
            (SELECT c, count(*)::int AS n FROM poll_votes pv,
               unnest(COALESCE(pv.picks, ARRAY[pv.choice]::smallint[])) AS c
             WHERE pv.poll_id = p.id GROUP BY c) v), '[]') AS counts,
          (SELECT count(*)::int FROM poll_votes WHERE poll_id = p.id) AS voters,
          NULL AS mine
        FROM polls p ORDER BY p.created DESC LIMIT 30`;
      return res.status(200).json({ polls: rows.map((p) => shape(p, true, true)) });
    }
    return res.status(200).json({ polls: await listFor(batch, user, Number(req.query.v) >= 2) });
  }

  if (req.method === 'POST' && b.action === 'vote') {
    const user = String(b.user || '');
    const id = Number(b.poll);
    if (!USER.test(user) || !Number.isInteger(id)) return res.status(400).json({ error: 'bad vote' });
    const [p] = await sql`
      SELECT batch, options, users, multi, (closed OR closes <= now()) AS ended FROM polls WHERE id = ${id}`;
    if (!p) return res.status(404).json({ error: 'That poll is gone.' });
    if (p.ended) return res.status(400).json({ error: 'This poll has closed.' });
    const raw = p.multi && Array.isArray(b.picks) ? b.picks : [b.choice];
    const picks = [...new Set(raw.map(Number))].sort((x, y) => x - y);
    if (!picks.length || picks.some((c) => !Number.isInteger(c) || c < 0 || c >= p.options.length)) {
      return res.status(400).json({ error: 'Pick an answer.' });
    }
    // Only phones that use the app, and for a batch's poll only that batch.
    const [u] = await sql`SELECT batch FROM users WHERE id = ${user}`;
    const forMe = p.users && p.users.length ? p.users.includes(user) : !p.batch || (u && u.batch === p.batch);
    if (!u || !forMe) return res.status(403).json({ error: 'This poll is not for you.' });
    const many = p.multi ? picks : null;
    await sql`
      INSERT INTO poll_votes (poll_id, user_id, choice, picks) VALUES (${id}, ${user}, ${picks[0]}, ${many})
      ON CONFLICT (poll_id, user_id) DO UPDATE SET choice = EXCLUDED.choice, picks = EXCLUDED.picks, at = now()`;
    return res.status(200).json({ ok: true, polls: await listFor(u.batch, user, Number(b.v) >= 2) });
  }

  const admin = isAdmin(req);
  const role = admin ? null : await roleOf(req);
  if (!admin && !(role && role.can.poll)) return res.status(401).json({ error: 'not allowed' });

  if (req.method === 'POST' && b.action === 'create') {
    const question = text(b.question, 140);
    const options = Array.isArray(b.options) ? b.options.map((o) => text(o, 60)).filter(Boolean) : [];
    const hours = Math.round(Number(b.hours) || 24);
    const results = RESULTS.includes(b.results) ? b.results : 'live';
    const multi = b.multi === true;
    if (!question) return res.status(400).json({ error: 'Write the question.' });
    if (options.length < 2 || options.length > 6 || new Set(options).size !== options.length) {
      return res.status(400).json({ error: 'Give 2 to 6 different answers.' });
    }
    if (hours < 1 || hours > 24 * 14) return res.status(400).json({ error: 'Open for 1 hour to 2 weeks.' });
    let batch = text(b.batch, 40).toLowerCase();
    if (batch && !BATCH.test(batch)) return res.status(400).json({ error: 'bad batch' });
    if (role) {
      batch = role.batch;
      const [{ n }] = await sql`
        SELECT count(*)::int AS n FROM notices
        WHERE by_user = ${role.user_id} AND created > now() - interval '1 day'`;
      if (n >= 10) return res.status(429).json({ error: 'At most 10 posts a day. Try again tomorrow.' });
    }
    const users = Array.isArray(b.users) ? [...new Set(b.users.map(String))] : [];
    if (users.length && role) return res.status(400).json({ error: 'not allowed' });
    if (users.length > 50 || users.some((x) => !USER.test(x))) return res.status(400).json({ error: 'bad users' });
    if (users.length) batch = '';
    const by = role ? `${role.name} (${role.label})` : sessionUser(req) || 'key';
    const byUser = role ? role.user_id : '';
    const [p] = await sql`
      INSERT INTO polls (batch, question, options, by_user, sent_by, closes, users, results, multi)
      VALUES (${batch}, ${question}, ${JSON.stringify(options)}::jsonb, ${byUser},
        ${role ? role.label : ''}, now() + make_interval(hours => ${hours}), ${users}, ${results}, ${multi})
      RETURNING id`;
    // quiet (admin only): no notification of its own, for a set of polls
    // that one notice announces.
    if (b.quiet === true && !role) return res.status(200).json({ ok: true, id: Number(p.id), pushed: null });
    // Everyone hears about it the usual way; the app shows the poll itself.
    const title = `${role ? role.label + ' poll' : 'Poll'}: ${question}`.slice(0, 120);
    const body = `Open Crony to vote: ${options.join(' / ')}`.slice(0, 500);
    const [n] = await sql`
      INSERT INTO notices (batch, title, body, sent_by, by_user, users)
      VALUES (${batch}, ${title}, ${body}, ${by}, ${byUser}, ${users}) RETURNING id`;
    const pushed = await pushNotice({ id: n.id, batch, title, body, users });
    return res.status(200).json({ ok: true, id: Number(p.id), pushed });
  }

  if (req.method === 'POST' && b.action === 'results') {
    const id = Number(b.poll);
    if (!Number.isInteger(id) || !RESULTS.includes(b.results)) return res.status(400).json({ error: 'bad poll' });
    const done = role
      ? await sql`UPDATE polls SET results = ${b.results} WHERE id = ${id} AND by_user = ${role.user_id} RETURNING id`
      : await sql`UPDATE polls SET results = ${b.results} WHERE id = ${id} RETURNING id`;
    if (!done.length) return res.status(404).json({ error: 'That poll is gone.' });
    return res.status(200).json({ ok: true });
  }

  if (req.method === 'POST' && b.action === 'close') {
    const id = Number(b.poll);
    if (!Number.isInteger(id)) return res.status(400).json({ error: 'bad poll' });
    if (role) await sql`UPDATE polls SET closed = true WHERE id = ${id} AND by_user = ${role.user_id}`;
    else await sql`UPDATE polls SET closed = true WHERE id = ${id}`;
    return res.status(200).json({ ok: true });
  }

  if (req.method === 'DELETE') {
    const id = Number(req.query.id);
    if (!Number.isInteger(id)) return res.status(400).json({ error: 'bad id' });
    const gone = role
      ? await sql`DELETE FROM polls WHERE id = ${id} AND by_user = ${role.user_id} RETURNING by_user, created`
      : await sql`DELETE FROM polls WHERE id = ${id} RETURNING by_user, created`;
    // Take back the notice that announced it, so phones stop showing it.
    if (gone.length) {
      const taken = await sql`
        DELETE FROM notices
        WHERE by_user = ${gone[0].by_user} AND body LIKE 'Open Crony to vote:%'
          AND created BETWEEN ${gone[0].created}::timestamptz - interval '1 minute'
                          AND ${gone[0].created}::timestamptz + interval '1 minute'
        RETURNING batch, users`;
      for (const n of taken) await pushTakeBack(n);
    }
    return res.status(200).json({ ok: true });
  }
  return res.status(400).json({ error: 'unknown action' });
};
