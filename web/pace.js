// Live encounter estimate and pace figures, ported from the metrics dashboard
// (ohcnetwork/care_metrics: src/lib/pace.ts and the helpers it uses from
// src/lib/metrics.ts). Keep the two in step: the wallpaper's running count is
// meant to read the same as the one on metrics.ohc.network.
(function (root) {
'use strict';

/* ── metrics.ts ─────────────────────────────────────────────────────────── */

const DAY = 86_400_000;
const MAX_GAP_DAYS = 4;
const toDay = d => Date.UTC(+d.slice(0, 4), +d.slice(5, 7) - 1, +d.slice(8, 10)) / DAY;
const fromDay = n => new Date(n * DAY).toISOString().slice(0, 10);
const addDays = (d, n) => fromDay(toDay(d) + n);

const keyCache = new Map();
function parseKey(key) {
  const hit = keyCache.get(key);
  if (hit) return hit;
  const i = key.indexOf('{');
  let parsed;
  if (i < 0) parsed = { name: key, labels: {} };
  else {
    const labels = {};
    const body = key.slice(i + 1, key.lastIndexOf('}'));
    const re = /([a-zA-Z_][a-zA-Z0-9_]*)="((?:[^"\\]|\\.)*)"/g;
    let m;
    while ((m = re.exec(body))) labels[m[1]] = m[2].replace(/\\(.)/g, (_, c) => (c === 'n' ? '\n' : c));
    parsed = { name: key.slice(0, i), labels };
  }
  keyCache.set(key, parsed);
  return parsed;
}

function sumSeries(list, length) {
  const out = new Array(length).fill(null);
  for (const s of list)
    for (let i = 0; i < length; i++) {
      const v = s[i];
      if (v == null) continue;
      out[i] = (out[i] ?? 0) + v;
    }
  return out;
}
const keysOf = (h, name) => Object.keys(h.series).filter(k => parseKey(k).name === name);
function metricTotal(h, name) {
  if (h.series[name]) return h.series[name];
  const keys = keysOf(h, name);
  if (!keys.length) return new Array(h.dates.length).fill(null);
  return sumSeries(keys.map(k => h.series[k]), h.dates.length);
}
function seriesFor(h, key) {
  if (h.series[key]) return h.series[key];
  if (Object.keys(parseKey(key).labels).length) return new Array(h.dates.length).fill(null);
  return metricTotal(h, key);
}
function lastValue(s) {
  for (let i = s.length - 1; i >= 0; i--) if (s[i] != null) return { value: s[i], index: i };
  return { value: null, index: -1 };
}
function dailyDelta(dates, s) {
  const out = new Array(s.length).fill(null);
  let pi = -1;
  for (let i = 0; i < s.length; i++) {
    const v = s[i];
    if (v == null) continue;
    if (pi >= 0) {
      const gap = toDay(dates[i]) - toDay(dates[pi]);
      if (gap === 1) out[i] = v - s[pi];
      else if (gap > 1 && gap <= MAX_GAP_DAYS + 1) {
        const total = v - s[pi];
        for (let j = pi + 1; j <= i; j++) {
          const k = toDay(dates[j]) - toDay(dates[pi]);
          const kPrev = j === pi + 1 ? 0 : toDay(dates[j - 1]) - toDay(dates[pi]);
          out[j] = Math.round((total * k) / gap) - Math.round((total * kPrev) / gap);
        }
      }
    }
    pi = i;
  }
  return out;
}
const IST_TIME = new Intl.DateTimeFormat('en-GB', { timeZone: 'Asia/Kolkata', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' });
const IST_DATE = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Kolkata' });
function partialDay(h) {
  if (!h?.dates.length || !h.fetched_at) return null;
  const i = h.dates.length - 1;
  const f = h.fetched_at[i];
  if (!f || h.status[i] !== 'ok') return null;
  const t = new Date(f);
  if (IST_DATE.format(t) !== h.dates[i]) return null;
  if (IST_TIME.format(t) >= '23:30') return null;
  return { date: h.dates[i], at: f };
}

/* ── pace.ts ────────────────────────────────────────────────────────────── */

const PACE_DAYS = 7;

function lastCompleteDate(h) {
  const p = partialDay(h);
  for (let i = h.dates.length - 1; i >= 0; i--) {
    if (h.status[i] !== 'ok' || p?.date === h.dates[i]) continue;
    return h.dates[i];
  }
  return null;
}
function paceEnd(histories) {
  let end = null;
  for (const h of histories) {
    const d = lastCompleteDate(h);
    if (d && (!end || d > end)) end = d;
  }
  return end;
}
/** Each instance's average daily increase over the `days` complete days ending at `end`, summed. */
function paceOf(histories, key, end, days = PACE_DAYS) {
  if (!end) return { perDay: null, instances: 0 };
  const start = addDays(end, -(days - 1));
  let perDay = 0, instances = 0;
  for (const h of histories) {
    const partial = partialDay(h)?.date;
    const deltas = dailyDelta(h.dates, seriesFor(h, key));
    let sum = 0, n = 0;
    h.dates.forEach((date, i) => {
      const d = deltas[i];
      if (d == null || date < start || date > end || date === partial) return;
      sum += d;
      n++;
    });
    if (n) { perDay += sum / n; instances++; }
  }
  return instances ? { perDay, instances } : { perDay: null, instances: 0 };
}
function labelKeys(histories, metric) {
  const set = new Set();
  for (const h of histories) for (const k of keysOf(h, metric)) set.add(k);
  return [...set];
}

// Live estimate
const LIVE_CAP_MS = 36 * 3_600_000;
function liveBases(histories, key, end) {
  const out = [];
  for (const h of histories) {
    const { value, index } = lastValue(seriesFor(h, key));
    if (value == null) continue;
    const at = Date.parse(h.fetched_at?.[index] ?? '');
    const perDay = paceOf([h], key, end).perDay ?? 0;
    out.push({ value, at: Number.isFinite(at) ? at : 0, perDay: Number.isFinite(at) ? Math.max(0, perDay) : 0 });
  }
  return out;
}
// Encounters bunch up in the day: 90.5% between 7 am and 7 pm IST in one hospital's records.
const DAY_SHARE = 0.9053, DAY_START = 7, DAY_END = 19;
const IST_OFFSET_MS = 5.5 * 3_600_000;
const DAY_HOURS = DAY_END - DAY_START, NIGHT_HOURS = 24 - DAY_HOURS;
const PER_HOUR_DAY = DAY_SHARE / DAY_HOURS, PER_HOUR_NIGHT = (1 - DAY_SHARE) / NIGHT_HOURS;
function hourIST(t) {
  const ist = t + IST_OFFSET_MS;
  const day = Math.floor(ist / DAY);
  return { day, hour: (ist - day * DAY) / 3_600_000 };
}
function activityDays(t) {
  const { day, hour: h } = hourIST(t);
  const today = h <= DAY_START ? h * PER_HOUR_NIGHT
    : h <= DAY_END ? DAY_START * PER_HOUR_NIGHT + (h - DAY_START) * PER_HOUR_DAY
    : DAY_START * PER_HOUR_NIGHT + DAY_HOURS * PER_HOUR_DAY + (h - DAY_END) * PER_HOUR_NIGHT;
  return day + today;
}
function activityAt(t) {
  const { hour } = hourIST(t);
  return (hour >= DAY_START && hour < DAY_END ? PER_HOUR_DAY : PER_HOUR_NIGHT) * 24;
}
const live = (b, now) => { const since = now - b.at; return since > 0 && since <= LIVE_CAP_MS; };
function estimateAt(bases, now) {
  const w = activityDays(now);
  let total = 0;
  for (const b of bases) {
    total += b.value;
    if (live(b, now)) total += b.perDay * (w - activityDays(b.at));
  }
  return total;
}
function rateAt(bases, now) {
  let perDay = 0;
  for (const b of bases) if (live(b, now)) perDay += b.perDay;
  return (perDay * activityAt(now)) / 86_400;
}

/* ── format.ts: rates ───────────────────────────────────────────────────── */

/** Average gap between two events at this daily rate: { value: 7.4, decimals: 1, unit: 'seconds' }. */
function everyParts(perDay) {
  const secs = 86_400 / perDay;
  const [v, unit] = secs < 59.5 ? [secs, 'second'] : secs < 3570 ? [secs / 60, 'minute']
    : secs < 47.5 * 3600 ? [secs / 3600, 'hour'] : [secs / 86_400, 'day'];
  const decimals = v < 9.95 ? 1 : 0;
  const value = Number(v.toFixed(decimals));
  return { value, decimals: Number.isInteger(value) ? 0 : decimals, unit: `${unit}${value === 1 ? '' : 's'}` };
}

/* ── The wallpaper's digest of index.json + recent history ─────────────── */

// Population of the states with a state-wide Care deployment (care_metrics coverage.json,
// 2026 projections). That file is bundled into the dashboard rather than served, so it lives here.
const COVERAGE_POPULATION = 193_009_000;

const ENCOUNTER_NAMES = {
  amb: 'outpatient visit', imp: 'inpatient visit', emer: 'emergency visit',
  obsenc: 'observation visit', hh: 'home health visit', vr: 'virtual visit',
};

/**
 * `data` is { index: <index.json>, histories: [<history.json, trimmed to recent days>] }.
 * Returns everything the wallpaper shows, the same way the dashboard's hero works it out.
 */
function digest(data) {
  const instances = data?.index?.instances ?? [];
  const histories = (data?.histories ?? []).filter(h => h && Array.isArray(h.dates) && h.series);
  if (!instances.length) return null;
  const retired = instances.filter(i => i.historic);
  const total = k => instances.reduce((a, i) => a + (i.latest?.[k] ?? 0), 0);
  const retiredTotal = k => retired.reduce((a, i) => a + (i.latest?.[k] ?? 0), 0);
  const end = paceEnd(histories);
  const bases = liveBases(histories, 'care_encounters', end);
  const care = paceOf(histories, 'care_encounters', end).perDay;
  const classes = labelKeys(histories, 'care_encounters_by_type')
    .map(key => ({ key, type: parseKey(key).labels.type ?? 'unknown', perDay: paceOf(histories, key, end).perDay ?? 0 }))
    .filter(c => c.perDay > 0 && c.type !== 'unknown')
    .sort((a, b) => b.perDay - a.perDay);
  return {
    bases,
    // final counts of retired deployments sit under the live count, as on the dashboard
    retiredEncounters: bases.length ? retiredTotal('encounters') : 0,
    counted: bases.reduce((a, b) => a + b.value, 0) + retiredTotal('encounters'),
    patients: total('patients'),
    facilities: total('facilities'),
    users: total('users'),
    deployments: instances.length,
    population: COVERAGE_POPULATION,
    carePerDay: care > 0 ? care : null,
    topClass: classes.length >= 2 ? { type: classes[0].type, name: ENCOUNTER_NAMES[classes[0].type] ?? classes[0].type + ' visit', perDay: classes[0].perDay } : null,
    updatedAt: data.index.generated_at ?? null,
    end,
  };
}

/* ── Loading ────────────────────────────────────────────────────────────── */

const DATA = 'https://metrics.ohc.network/data/';
// Only the last couple of weeks matter: 7 pace days, a day before them, and up to MAX_GAP_DAYS of
// missed crawls bridged in front. The macOS app trims the same way (MetricsFeed.trimmed).
const KEEP_DAYS = 16;
const KEEP = /^care_(encounters|encounters_by_type|patients_registered|facilities|users)(\{|$)/;
function trim(h) {
  const last = h.dates[h.dates.length - 1];
  if (!last) return h;
  const cutoff = addDays(last, -KEEP_DAYS);
  let s = h.dates.findIndex(d => d >= cutoff);
  if (s < 0) s = h.dates.length;
  const series = {};
  for (const [k, v] of Object.entries(h.series || {})) if (KEEP.test(k)) series[k] = v.slice(s);
  return { id: h.id, dates: h.dates.slice(s), status: (h.status || []).slice(s), fetched_at: (h.fetched_at || []).slice(s), series };
}
/** Outside the app (a browser tab, another wallpaper host) the page fetches the public data itself. */
async function load(fetchImpl = fetch) {
  const get = async url => { const r = await fetchImpl(url); if (!r.ok) throw new Error(url + ' ' + r.status); return r.json(); };
  const index = await get(DATA + 'index.json');
  const ids = (index.instances || []).filter(i => !i.historic).map(i => i.id);
  const histories = await Promise.all(ids.map(id => get(DATA + id + '/history.json').then(trim, () => null)));
  return { index, histories: histories.filter(Boolean) };
}

const api = { digest, load, trim, estimateAt, rateAt, activityAt, everyParts, paceOf, paceEnd, liveBases, LIVE_CAP_MS };
if (typeof module === 'object' && module.exports) module.exports = api;
else root.CarePace = api;
})(typeof window !== 'undefined' ? window : globalThis);
