#!/usr/bin/env node
/**
 * turbo-task-status.mjs
 *
 * Reads one task out of a turbo `--dry=json` output or a `--summarize` run
 * summary (both share the task schema). Used by the build-android and
 * build-ios cache gates in .github/workflows/ci.yml.
 *
 *   status <file|dir> <taskId>
 *     Prints "<HIT|MISS> <hash>". <dir> must hold exactly one *.json (pass
 *     .turbo/runs after a --summarize run). Fails with an ::error:: line,
 *     instead of a silent MISS, when the task is missing, has no script or
 *     has an unexpected cache status.
 *
 *   diff <before> <after> <taskId>
 *     Same hash: prints one line, no annotation. Different hash: one
 *     ::warning:: naming every changed hash input, then the details: input
 *     files added/removed/changed, task and global env entries (names and
 *     turbo's hashes, never values), global files and hashes, external
 *     dependency hashes, upstream task hashes, the resolved task definition
 *     and CLI arguments. Always exits 0 unless a file or the task is unreadable.
 *
 * Dependency-free (Node >= 18).
 */
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

const fail = (message) => {
  console.error(`::error::${message}`);
  process.exit(1);
};

const resolveJson = (path) => {
  let stat;
  try {
    stat = statSync(path);
  } catch (error) {
    fail(`cannot read ${path}: ${error.code || error.message}`);
  }
  if (!stat.isDirectory()) return path;
  const files = readdirSync(path).filter((f) => f.endsWith('.json'));
  if (files.length !== 1) {
    fail(`expected one turbo run summary in ${path}, found ${files.length}`);
  }
  return join(path, files[0]);
};

const load = (path) => {
  const file = resolveJson(path);
  try {
    return { file, run: JSON.parse(readFileSync(file, 'utf8')) };
  } catch (error) {
    return fail(`cannot read turbo JSON ${file}: ${error.message}`);
  }
};

const findTask = ({ file, run }, taskId) => {
  const tasks = Array.isArray(run.tasks) ? run.tasks : [];
  const found = tasks.filter((t) => t.taskId === taskId);
  if (found.length !== 1) {
    const ids = tasks.map((t) => t.taskId).join(', ') || 'none';
    fail(
      `expected one ${taskId} task in ${file}, found ${found.length} (tasks: ${ids})`
    );
  }
  return found[0];
};

const status = (path, taskId) => {
  const loaded = load(path);
  const task = findTask(loaded, taskId);
  if (task.command === '<NONEXISTENT>') {
    fail(`${taskId} has no ${task.task} script`);
  }
  const cacheStatus = task.cache && task.cache.status;
  if (cacheStatus !== 'HIT' && cacheStatus !== 'MISS') {
    fail(`${taskId}: unexpected cache status ${JSON.stringify(cacheStatus)}`);
  }
  if (typeof task.hash !== 'string' || task.hash === '') {
    fail(`${taskId}: no task hash`);
  }
  console.log(`${cacheStatus} ${task.hash}`);
};

const short = (hash) =>
  typeof hash === 'string' && hash.length > 12 ? hash.slice(0, 12) : hash;

// { path: hash } maps (task inputs, global files).
const diffMap = (label, before = {}, after = {}) => {
  const lines = [];
  const keys = new Set([
    ...Object.keys(before || {}),
    ...Object.keys(after || {}),
  ]);
  for (const key of [...keys].sort()) {
    const a = before ? before[key] : undefined;
    const b = after ? after[key] : undefined;
    if (a === b) continue;
    if (a === undefined) lines.push(`${label} added: ${key} (${short(b)})`);
    else if (b === undefined) {
      lines.push(`${label} removed: ${key} (was ${short(a)})`);
    } else lines.push(`${label} changed: ${key} (${short(a)} -> ${short(b)})`);
  }
  return lines;
};

// turbo lists env entries as "NAME=<sha256 of the value>"; only the name and
// a shortened hash are printed.
const envEntries = (vars) => {
  const map = {};
  if (!vars) return map;
  for (const kind of ['configured', 'inferred', 'passthrough']) {
    for (const entry of vars[kind] || []) {
      const at = entry.indexOf('=');
      const name = at === -1 ? entry : entry.slice(0, at);
      map[`${kind} ${name}`] = at === -1 ? '' : entry.slice(at + 1);
    }
  }
  return map;
};

const diffValue = (label, a, b) => {
  const left = JSON.stringify(a);
  const right = JSON.stringify(b);
  return left === right ? [] : [`${label} changed: ${left} -> ${right}`];
};

// Per key of the resolved task definition; array keys (inputs, outputs, env,
// dependsOn) list the entries added and removed instead of the whole array.
const diffDefinition = (a = {}, b = {}) => {
  const lines = [];
  const keys = new Set([...Object.keys(a || {}), ...Object.keys(b || {})]);
  for (const key of [...keys].sort()) {
    const x = a ? a[key] : undefined;
    const y = b ? b[key] : undefined;
    if (JSON.stringify(x) === JSON.stringify(y)) continue;
    if (Array.isArray(x) && Array.isArray(y)) {
      const added = y.filter((v) => !x.includes(v));
      const removed = x.filter((v) => !y.includes(v));
      lines.push(
        `task definition ${key} changed: added ${JSON.stringify(added)}, removed ${JSON.stringify(removed)}`
      );
    } else {
      lines.push(...diffValue(`task definition ${key}`, x, y));
    }
  }
  return lines;
};

const upstreamHashes = (run, task) => {
  const map = {};
  for (const id of task.dependencies || []) {
    const dep = (run.tasks || []).find((t) => t.taskId === id);
    map[id] = dep ? dep.hash : '<not in run>';
  }
  return map;
};

const diff = (beforePath, afterPath, taskId) => {
  const before = load(beforePath);
  const after = load(afterPath);
  const a = findTask(before, taskId);
  const b = findTask(after, taskId);
  if (a.hash === b.hash) {
    console.log(`${taskId}: hash ${b.hash} unchanged`);
    return;
  }

  const ga = before.run.globalCacheInputs || {};
  const gb = after.run.globalCacheInputs || {};
  const sa = a.environmentVariables && a.environmentVariables.specified;
  const sb = b.environmentVariables && b.environmentVariables.specified;
  const gsa = ga.environmentVariables && ga.environmentVariables.specified;
  const gsb = gb.environmentVariables && gb.environmentVariables.specified;
  const lines = [
    ...diffMap('input', a.inputs, b.inputs),
    ...diffMap(
      'task env',
      envEntries(a.environmentVariables),
      envEntries(b.environmentVariables)
    ),
    ...diffValue('task env list', sa, sb),
    ...diffValue(
      'task external dependencies hash',
      a.hashOfExternalDependencies,
      b.hashOfExternalDependencies
    ),
    ...diffMap(
      'upstream task',
      upstreamHashes(before.run, a),
      upstreamHashes(after.run, b)
    ),
    ...diffDefinition(a.resolvedTaskDefinition, b.resolvedTaskDefinition),
    ...diffValue('task CLI arguments', a.cliArguments, b.cliArguments),
    ...diffValue('task framework', a.framework, b.framework),
    ...diffValue('task env mode', a.envMode, b.envMode),
    ...diffMap('global file', ga.files, gb.files),
    ...diffMap(
      'global env',
      envEntries(ga.environmentVariables),
      envEntries(gb.environmentVariables)
    ),
    ...diffValue('global env list', gsa, gsb),
    ...diffValue(
      'global external dependencies hash',
      ga.hashOfExternalDependencies,
      gb.hashOfExternalDependencies
    ),
    ...diffValue(
      'global internal dependencies hash',
      ga.hashOfInternalDependencies,
      gb.hashOfInternalDependencies
    ),
    ...diffValue('global engines', ga.engines, gb.engines),
    ...diffValue('global root key', ga.rootKey, gb.rootKey),
    ...diffValue('run env mode', before.run.envMode, after.run.envMode),
    ...diffValue(
      'turbo version',
      before.run.turboVersion,
      after.run.turboVersion
    ),
    ...diffValue(
      'framework inference',
      before.run.frameworkInference,
      after.run.frameworkInference
    ),
  ];

  const shown = lines.slice(0, 10);
  if (lines.length > shown.length) {
    shown.push(`${lines.length - shown.length} more below`);
  }
  const culprits = lines.length
    ? shown.join('; ')
    : 'no difference in any field this script compares (a hash input turbo does not report)';
  console.log(
    `::warning title=${taskId} hash changed::${a.hash} (${before.file}) -> ${b.hash} (${after.file}). Changed: ${culprits}`
  );
  for (const line of lines) console.log(`  ${line}`);
};

const [mode, ...args] = process.argv.slice(2);
if (mode === 'status' && args.length === 2) {
  status(args[0], args[1]);
} else if (mode === 'diff' && args.length === 3) {
  diff(args[0], args[1], args[2]);
} else {
  fail(
    'usage: turbo-task-status.mjs status <file|dir> <taskId> | diff <before> <after> <taskId>'
  );
}
