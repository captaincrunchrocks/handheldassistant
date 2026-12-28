// Manage page: which tasks and notes are on the display, from any browser. Talks to the hub only;
// the display gets the result from the phone page, over Bluetooth.
import { sortTasks, screenText, latestNotes, twoLines, dueLabel, minuteISO, MAX_TASKS, MAX_NOTES } from './core.js';
import { preview } from './preview.js';

const $ = id => document.getElementById(id);
// Everything typed, spoken or fetched goes in as text, never as markup.
const el = (tag, props = {}, ...kids) => { const e = Object.assign(document.createElement(tag), props); e.append(...kids.filter(k => k != null)); return e; };
const uid = () => 'l' + Date.now().toString(36) + Math.random().toString(36).slice(2, 7);
const stored = () => { try { return JSON.parse(localStorage.getItem('ha.hub')) || {}; } catch { return {}; } };      // shared with the phone page
let hub = stored(), kind = 'tasks', data, rev, pin, ready = false, at = 0, problem = '';
const picked = new Set();
const wipe = () => { data = { tasks: new Map(), events: new Map(), notes: new Map() }; rev = 0; pin = ''; ready = false; at = 0; problem = ''; picked.clear(); };
wipe();

async function api(path, method, body) {
  let r;
  try { r = await fetch(hub.url.replace(/\/*$/, '/') + 'api/' + path, { method, signal: AbortSignal.timeout?.(20000), body: body && JSON.stringify(body),
    headers: { Authorization: 'Bearer ' + hub.token, ...(body && { 'Content-Type': 'application/json' }) } }); }
  catch { throw Error('the hub did not answer'); }
  if (!r.ok) throw Object.assign(Error(r.status === 401 ? 'the token is wrong' : r.status === 404 ? 'it is gone' : 'the hub answered ' + r.status), { status: r.status });
  return r.json();
}
let running = null;
const refresh = () => running ||= load().finally(() => running = null);
async function load() {
  if (!hub.url || !hub.token) return render();
  const from = hub;
  try {
    let s = await api('sync?since=' + rev);
    if (s.rev < rev) { wipe(); s = await api('sync?since=0'); }           // a restored database
    const screen = await api('screen');
    if (from !== hub) return;
    for (const k in data) for (const x of s[k] || []) x.deleted ? data[k].delete(x.id) : data[k].set(x.id, x);
    rev = s.rev; pin = screen.pin?.text || ''; ready = !!s.hides; at = Date.now(); problem = '';
    for (const id of picked) if (!data[kind].has(id)) picked.delete(id);
  } catch (e) {
    if (from !== hub) return;
    if (e.status === 401) { $('url').value = hub.url; hub = {}; wipe(); render(); $('loginbad').textContent = 'The hub refused the token.'; $('loginbad').hidden = false; return; }
    problem = e.message;
  }
  render();
}

// ---------- changes ----------
// Each is one small request. A refresh follows, so the page shows what the hub really has.
let busy = false;
async function each(ids, f) {
  if (busy) return 0;
  busy = true; render();
  let n = 0, bad = '';
  for (const id of ids) try { await f(id); n++; } catch (e) { bad = e.message; if (!e.status) break; }
  busy = false; await running; await refresh();
  if (bad) toast(`${n} of ${ids.length} changed: ${bad}`);
  return bad ? 0 : n;
}
const many = (n, k = kind) => `${n} ${k === 'tasks' ? 'task' : 'note'}${n === 1 ? '' : 's'}`;
async function setHidden(ids, hidden, k = kind) {
  if (await each(ids, id => api(`${k}/${id}`, 'PATCH', { hidden }))) toast(`${many(ids.length, k)} ${hidden ? 'off' : 'on'} the display`, 'Undo', () => setHidden(ids, !hidden, k));
}
async function setDone(ids, done) {
  if (await each(ids, id => api('tasks/' + id, 'PATCH', { done }))) toast(`${many(ids.length, 'tasks')} ${done ? 'done' : 'open again'}`, 'Undo', () => setDone(ids, !done));
}
async function del(ids, k = kind) {
  const old = ids.map(id => data[k].get(id)).filter(Boolean), claude = k === 'tasks' && old.some(x => x.source === 'claude' && !x.done);
  if (await each(ids, id => api(`${k}/${id}`, 'DELETE')))
    toast(`${many(old.length, k)} deleted.${claude ? ' Claude may add its own again at the next sync; Mark done or Take off prevents that.' : ''}`, 'Undo', () =>
      each(old, async ({ id, rev, deleted, created_at, updated_at, done, done_at, ...x }) => { const n = await api(k, 'POST', { ...x, id: uid() }); if (done) await api('tasks/' + n.id, 'PATCH', { done }); }));
}

// ---------- editor ----------
// Claude's copied tasks end with a line it finds them by. It is kept out of the editor and put back.
const MARK = /(?:^|\n)[a-z]+:\S+ due=\S+\s*$/;
let editing = null;
function edit(x) {
  editing = x || null;
  const t = kind === 'tasks', due = x?.due || '';
  $('boxhead').textContent = (x ? 'Edit ' : 'New ') + (t ? 'task' : 'note'); $('f-task').hidden = !t; $('f-note').hidden = t; $('del').hidden = !x;
  $('title').value = x?.title || ''; $('day').value = due.slice(0, 10); $('clock').value = due.slice(11, 16); $('high').checked = x?.priority === 2;
  $('details').value = (x?.notes || '').replace(MARK, ''); $('note').value = x?.text || ''; $('onscreen').checked = !x?.hidden;
  $('box').showModal(); $(t ? 'title' : 'note').focus();
}
$('form').onsubmit = async e => {
  e.preventDefault();
  if (busy) return;
  const x = editing, k = kind, hidden = !$('onscreen').checked; let body;
  if (k === 'tasks') {
    const title = $('title').value.trim(), d = $('day').value, c = $('clock').value;
    if (!title) return $('title').focus();
    if (c && !d) { toast('Choose a date for that time'); return $('day').focus(); }
    const mark = (x?.notes || '').match(MARK)?.[0].trim();
    body = { title, due: d + (c ? 'T' + c : ''), priority: $('high').checked ? 2 : x?.priority === 0 ? 0 : 1, notes: [$('details').value.trim(), mark].filter(Boolean).join('\n'), hidden };
  } else {
    const text = $('note').value.trim();
    if (!text) return $('note').focus();
    body = { text, hidden };
  }
  if (x) body = Object.fromEntries(Object.entries(body).filter(([f, v]) => v !== (x[f] ?? '')));      // only what changed here
  if (x && !Object.keys(body).length) return $('box').close();
  const id = x?.id || uid();                                             // the same id if Save is tapped again: never two
  $('form').querySelector('.main').disabled = true;
  try {
    if (x) await api(`${k}/${x.id}`, 'PATCH', body); else await api(k, 'POST', { ...body, id, ...(k === 'notes' && { at: new Date().toISOString() }), source: 'app' });
    $('box').close(); toast('Saved');
  } catch (e) { toast('Not saved: ' + e.message); }                      // the text stays in the box
  $('form').querySelector('.main').disabled = false;
  await running; refresh();
};
$('cancel').onclick = () => $('box').close();
$('del').onclick = () => { $('box').close(); del([editing.id]); };

// ---------- page ----------
const FROM = { claude: 'from Claude', meeting: 'from a meeting', voice: 'by voice' };
const has = (x, q) => !q || [x.title, x.notes, x.text].some(s => s?.toLowerCase().includes(q));
function lists() {
  const all = [...data[kind].values()], l = kind === 'tasks' ? sortTasks(all) : all.sort((a, b) => new Date(b.at) - new Date(a.at));
  return { on: l.filter(x => !x.hidden), off: l.filter(x => x.hidden), done: kind === 'tasks' ? all.filter(t => t.done).sort((a, b) => (b.done_at || '').localeCompare(a.done_at || '')) : [] };
}
const when = s => { const d = new Date(s); return isNaN(d) ? '' : d.toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short' }) + ' ' + minuteISO(d).slice(11); };
const dueFull = s => { const l = dueLabel(s); return l === 'Late' ? 'Late, was due ' + new Date(s.slice(0, 10) + 'T12:00').toLocaleDateString('en-GB', { day: 'numeric', month: 'short' }) : l; };
function row(x, waits, first) {
  const t = kind === 'tasks', name = t ? x.title : x.short || twoLines(x.text), sub = [t ? x.due && dueFull(x.due) : when(x.at), FROM[x.source], waits && 'waits for space'].filter(Boolean).join(' · ');
  const box = el('input', { type: 'checkbox', checked: picked.has(x.id), ariaLabel: 'Select ' + name, onchange: () => { box.checked ? picked.add(x.id) : picked.delete(x.id); render(); } });
  return el('li', { className: (picked.has(x.id) ? 'on' : '') + (first ? ' cut' : '') }, el('label', { className: 'pick' }, box),
    el('button', { className: 't', type: 'button', title: 'Edit', onclick: () => edit(x) }, el('span', { textContent: name }), el('small', {}, t && x.priority === 2 ? el('span', { className: 'high', textContent: 'High' + (sub ? ' · ' : '') }) : null, sub)),
    el('button', { textContent: x.hidden ? 'Put on' : 'Take off', ariaLabel: (x.hidden ? 'Put on the display: ' : 'Take off the display: ') + name, disabled: busy || !ready, onclick: () => setHidden([x.id], !x.hidden) }));
}
let drawn = '';
function render() {
  const signed = !!(hub.url && hub.token);
  $('login').hidden = signed; $('app').hidden = !signed; $('out').hidden = !signed;
  if (!signed) { $('picked').hidden = true; return; }
  const old = at && !ready;
  $('state').className = problem || old ? 'warn' : 'dim';
  $('state').textContent = problem ? `Not up to date: ${problem}. It tries again by itself.` : !at ? 'Loading' : old ? 'The hub on the Pi needs its update before things can be taken off the display.'
    : 'Changes are saved on the hub at once. The display follows when the phone page is open and connected to it.';
  const q = $('find').value.trim().toLowerCase(), key = JSON.stringify([rev, pin, kind, q, [...picked], busy, ready, problem, !!at, minuteISO().slice(0, 10)]);
  if (key === drawn) return;                                             // the refresh every 30 s leaves the page alone
  drawn = key;
  document.querySelectorAll('.tabs button').forEach(b => b.setAttribute('aria-pressed', b.dataset.k === kind));
  $('new').textContent = kind === 'tasks' ? 'New task' : 'New note'; $('new').disabled = !at;
  const { on, off, done } = lists(), max = kind === 'tasks' ? MAX_TASKS : MAX_NOTES, none = s => el('li', { className: 'empty', textContent: q ? 'Nothing found' : !at ? 'Loading' : s });
  const a = on.map((x, i) => [x, i]).filter(([x]) => has(x, q)), b = off.filter(x => has(x, q));
  $('h-on').textContent = `On the display (${on.length > max ? `${max} of ${on.length}` : on.length})`; $('h-off').textContent = `Not on the display (${off.length})`;
  $('on').replaceChildren(...a.length ? a.map(([x, i]) => row(x, i >= max, i === max)) : [none(kind === 'tasks' ? 'No tasks on the display' : 'No notes on the display')]);
  $('off').replaceChildren(...b.length ? b.map(x => row(x)) : [none('Everything is on the display')]);
  document.querySelectorAll('[data-all]').forEach((c, i) => { const l = i ? b : a.map(([x]) => x), n = l.filter(x => picked.has(x.id)).length; c.checked = n > 0 && n === l.length; c.indeterminate = n > 0 && n < l.length; c.disabled = !l.length;
    c.ariaLabel = 'Select all ' + (i ? 'not on the display' : 'on the display'); c.onchange = () => { l.forEach(x => c.checked ? picked.add(x.id) : picked.delete(x.id)); render(); }; });
  $('donebox').hidden = !done.length; $('h-done').textContent = `Done (${done.length})`;
  $('done').replaceChildren(...done.filter(x => has(x, q)).slice(0, 30).map(x => el('li', { style: 'padding-inline-start:14px' }, el('span', { className: 't' }, x.title, el('small', { textContent: 'Done ' + when(x.done_at) })),
    el('button', { textContent: 'Reopen', ariaLabel: 'Reopen: ' + x.title, disabled: busy, onclick: () => setDone([x.id], false) }))));
  $('picked').hidden = !picked.size; $('count').textContent = many(picked.size) + ' selected';
  const sel = [...picked].map(id => data[kind].get(id)).filter(Boolean);
  document.querySelectorAll('[data-do]').forEach(b => { const w = b.dataset.do; b.hidden = w === 'done' && kind !== 'tasks' || w === 'show' && !sel.some(x => x.hidden) || w === 'hide' && !sel.some(x => !x.hidden); b.disabled = busy || /show|hide/.test(w) && !ready; });
  preview($('eink'), screenText([...data.tasks.values()], [...data.events.values()], pin, undefined, latestNotes([...data.notes.values()])), { text: 'Hold the remote button to talk', remote: true, phone: true }, kind === 'tasks' ? 1 : 2);
}
let toastT = 0;
function toast(s, act, f) {
  const [t, b] = $('toast').children, host = $('box').open ? $('box') : document.body;
  host.append($('toast'));                                               // an open dialog covers everything outside it
  t.textContent = s; b.textContent = act || 'OK'; b.type = 'button'; b.onclick = () => { $('toast').hidden = true; f?.(); };
  $('toast').hidden = false; clearTimeout(toastT); toastT = setTimeout(() => $('toast').hidden = true, 9000);
}
$('box').onclose = () => document.body.append($('toast'));
document.querySelectorAll('.tabs button').forEach(b => b.onclick = () => { kind = b.dataset.k; picked.clear(); $('find').value = ''; render(); });
document.querySelectorAll('[data-do]').forEach(b => b.onclick = () => {
  const ids = [...picked], what = b.dataset.do, need = h => ids.filter(id => !!data[kind].get(id)?.hidden === h);
  picked.clear();
  ({ show: () => setHidden(need(true), false), hide: () => setHidden(need(false), true), done: () => setDone(ids, true), delete: () => del(ids), none: render })[what]();
});
$('find').oninput = () => { picked.clear(); render(); };
$('new').onclick = () => edit();
function signOut() { hub = {}; localStorage.removeItem('ha.hub'); wipe(); drawn = ''; $('token').value = ''; if ($('box').open) $('box').close(); render(); }
$('out').onclick = signOut;
$('login').onsubmit = e => {
  e.preventDefault();
  const url = $('url').value.trim(), token = $('token').value.trim(), bad = $('loginbad');
  bad.hidden = /^https:\/\//.test(url) || /^http:\/\/localhost/.test(url);
  if (!bad.hidden) { bad.textContent = 'The address must start with https://'; return; }
  hub = { url, token }; localStorage.setItem('ha.hub', JSON.stringify(hub)); wipe(); $('token').value = ''; render(); running = null; refresh();
};
render(); refresh();
setInterval(() => { if (!document.hidden && !busy) refresh(); }, 30000);
document.addEventListener('visibilitychange', () => { if (!document.hidden) refresh(); });
