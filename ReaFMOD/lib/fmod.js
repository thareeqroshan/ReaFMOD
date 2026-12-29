// ReaFMOD, the part that runs inside FMOD Studio. REAPER sends it over the Script Server port.
//
// It knows no FMOD object types by heart: what exists, which settings it has and what fits inside it
// is read from studio.project.model. That is what lets one builder make any kind of event.
//
// REAPER sends a tree of nodes:
//   {k: key, t: type, n: name, r: row, auto: made by us without a row, files: [{k, f: path in Assets, new: written just now, length}],
//    set: [{k: setting or link, v: value, l: label, r: row, auto, guess: known better after the render}], in: [nodes],
//    c: {p: parameter, min, max, whole, names} of a condition, on: the same for a place on a parameter sheet, see spot(),
//    needs: what an event needs from a parameter, see grow(), any: the settings that the name of an LFO, AHDSR or Random can mean}
// and a memory {key: {id, set: {setting: value we wrote last}, name: the name we gave it}}.
//
// Rules for changing an existing project:
//   1. An object we made is found again by its id, so renaming or moving it in FMOD is fine.
//   2. A setting is only written if it still has the value we wrote last. Changed by hand = kept. The same goes for a name.
//   3. Something of ours that was deleted inside an event stays deleted.
//   4. Nothing is ever deleted by ReaFMOD.
//   5. What the whole project shares only grows: a parameter gets more labels or a wider range, never fewer or other ones.
(function () {
  var P = studio.project, M = P.model;

  // ---------- reading the model ----------
  var superCache = {};
  function kinds(type) { // the model lists direct parents only, so follow the chain
    if (superCache[type]) return superCache[type];
    var all = [type];
    for (var i = 0; i < all.length; i++) {
      var s = M[all[i]].superEntities;
      for (var j = 0; j < s.length; j++) if (all.indexOf(s[j]) < 0) all.push(s[j]);
    }
    return superCache[type] = all;
  }
  function fits(type, wanted) { return kinds(type).indexOf(wanted) >= 0; }
  function rels(o) { return M[o.entity].relationships; }
  function props(o) { return M[o.entity].properties; }
  function dests(o, r) { return o.relationships[r] ? o.relationships[r].destinations.slice() : []; }
  function one(rel) { return rel.cardinality === 'ToOne'; }
  var all = null;
  function concrete() { if (!all) { all = []; for (var t in M) if (M[t] && M[t].isAbstract === false && M[t].relationships) all.push(t); } return all; }

  function needed(o, r) { // some links are only required when another one is empty: "!owner && !scattererOwner"
    var q = String(rels(o)[r].isRequired);
    if (q === 'true' || q === 'false') return q === 'true';
    return q.split('&&').every(function (x) { var m = /^\s*!(\w+)\s*$/.exec(x); return m ? !dests(o, m[1]).length : false; });
  }

  // The object plus the parts that belong only to it (a track and its mixer, an event and its timeline), nearest first.
  // The strip that takes an event to its bus comes last: the event editor does not show it. What people set there is on the Master track.
  function parts(o) {
    var out = [o], seen = {}, last = {}; seen[o.id] = 1;
    for (var i = 0; i < out.length; i++) for (var r in rels(out[i])) {
      if (!one(rels(out[i])[r]) || /^ui/.test(r)) continue;
      var d = dests(out[i], r)[0];
      if (!d || seen[d.id]) continue;
      for (var q in rels(d)) if (one(rels(d)[q]) && (dests(d, q)[0] || {}).id === out[i].id) { seen[d.id] = 1; if (r === 'mixerInput' || last[out[i].id]) last[d.id] = 1; out.push(d); break; }
    }
    return out.filter(function (x) { return !last[x.id]; }).concat(out.filter(function (x) { return last[x.id]; }));
  }
  function holder(objects, k) { // the nearest one with this setting or link. The Master track has an Output too, but only the last strip needs one
    var all = objects.filter(function (x) { return props(x)[k] || rels(x)[k] && !/^ui/.test(k); });
    return all.filter(function (x) { return rels(x)[k] && String(rels(x)[k].isRequired) !== 'false'; })[0] || all[0];
  }
  function nameHolder(o) { return parts(o).filter(function (x) { return props(x).name !== undefined; })[0]; }
  function nameOf(o) { return (nameHolder(o) || {}).name; }
  function alive(id) { // FMOD still returns objects that were deleted, so ask if they are valid
    var o; try { o = P.lookup(id); } catch (e) { return null; }
    return o && o.isValid ? o : null;
  }
  function eventOf(o) {
    for (var i = 0; o && i < 12; i++) {
      if (o.entity === 'Event' || o.entity === 'Snapshot') return o;
      var up = null;
      ['audioTrack', 'markerTrack', 'owner', 'scattererOwner', 'bus', 'groupTrack', 'returnTrack', 'mixer', 'event'].some(function (r) { return rels(o)[r] && one(rels(o)[r]) && (up = dests(o, r)[0]); });
      o = up;
    }
    return null;
  }

  function chosenByName(t) { return M[t].properties.name !== undefined && (!!M[t].relationships.folder || fits(t, 'MixerStrip')) && !/Folder/.test(t); }
  function holds(owner, type) { // the other side needs its owner, so this is "inside" and not a choice
    if (!M[type]) return false;
    for (var q in M[type].relationships) { var b = M[type].relationships[q]; if (one(b) && String(b.isRequired) === 'true' && q !== 'folder' && q !== 'output' && fits(owner, b.destinationType)) return true; }
    return false;
  }

  var hosted = {};
  function holders(X) { // this type and the parts every object of it has: the types that hold its settings
    if (hosted[X]) return hosted[X];
    var hosts = [X], i;
    if (X === 'ParameterProxy') hosts.push('ParameterPreset'); // settings of a parameter live on its preset
    for (i = 0; i < hosts.length; i++) for (var r in M[hosts[i]].relationships) {
      var d = M[hosts[i]].relationships[r], part = d.destinationType;
      if (!one(d) || /^ui/.test(r) || !M[part] || M[part].isAbstract || String(d.isRequired) !== 'true' || chosenByName(part) && !holds(hosts[i], part)) continue;
      if (hosts.some(function (h) { return fits(h, part) || fits(part, h); })) continue; // the way back up, not a part
      var back = M[part].relationships;
      for (var q in back) if (one(back[q]) && !/^ui/.test(q) && fits(hosts[i], back[q].destinationType)) { hosts.push(part); break; }
    }
    return hosted[X] = hosts;
  }

  // Event Instrument, Snapshot Instrument, Send, Plug-in: these cannot exist without something they play or feed.
  // The box of such a row names that thing.
  var aims = {};
  function aim(t) {
    if (aims[t] !== undefined) return aims[t];
    var R = M[t].relationships; aims[t] = null;
    if (R.owner || R.audioTrack) for (var r in R) {
      if (!one(R[r]) || String(R[r].isRequired) !== 'true' || /^(folder|output|owner|audioTrack|scattererOwner)$/.test(r)) continue;
      var to = R[r].destinationType;
      if (to === 'Plugin' || concrete().some(function (x) { return fits(x, to) && chosenByName(x); })) { aims[t] = { r: r, to: to }; break; }
    }
    return aims[t];
  }
  function plays(ctx, from, id) { // an event that plays itself, also through other events, crashes FMOD Studio
    if (!ctx.job.edges) ctx.job.edges = M.EventSound.findInstances().filter(function (s) { return s.isValid && s.event; }).map(function (s) { return [(eventOf(s) || {}).id, s.event.id]; });
    var todo = [from], seen = {};
    while (todo.length) {
      var x = todo.pop(); if (x === id) return true; if (seen[x]) continue; seen[x] = 1;
      ctx.job.edges.forEach(function (e) { if (e[0] === x) todo.push(e[1]); });
    }
    return false;
  }

  // ---------- making and placing ----------
  function link(o, r, d) {
    if (dests(o, r).some(function (x) { return x.id === d.id; })) return;
    if (one(rels(o)[r])) o[r] = d; else o.relationships[r].add(d);
  }
  function complete(o) { // required parts that can belong only to this object and that FMOD did not make itself
    for (var r in rels(o)) {
      var d = rels(o)[r];
      if (!one(d) || String(d.isRequired) !== 'true' || dests(o, r).length || M[d.destinationType].isAbstract) continue;
      var back = M[d.destinationType].relationships;
      for (var q in back) if (one(back[q]) && String(back[q].isRequired) === 'true' && fits(o.entity, back[q].destinationType)) {
        var n = P.create(d.destinationType);
        if (!dests(o, r).length) link(o, r, n);
        break;
      }
    }
  }
  function place(o, above) {
    if (above.length) for (var r in rels(o)) // the row above comes first
      if (one(rels(o)[r]) && String(rels(o)[r].isRequired) !== 'false' && !dests(o, r).length && fits(above[0].entity, rels(o)[r].destinationType)) { link(o, r, above[0]); break; }
    parts(o).forEach(function (p) { connect(p, above); }); // also its parts: a track's mixer needs an output, or it stays silent
    if (!o.isValid) throw Error(o.entity + ' does not fit here');
  }
  function connect(o, above) { // give every required link that is still empty the nearest thing that fits
    for (var r in rels(o)) {
      if (!one(rels(o)[r]) || dests(o, r).length || !needed(o, r)) continue;
      var want = rels(o)[r].destinationType, found = null, i, j, p, k;
      for (i = 0; !found && i < above.length; i++) { p = parts(above[i]); for (j = 0; !found && j < p.length; j++) if (fits(p[j].entity, want)) found = p[j]; }
      for (i = 0; !found && i < above.length; i++) for (k in rels(above[i])) // a container the event already has, such as a marker track
        if (!found && !one(rels(above[i])[k]) && fits(want, rels(above[i])[k].destinationType)) found = dests(above[i], k).filter(function (x) { return fits(x.entity, want); })[0] || null;
      if (!found && above.length && !M[want].isAbstract) { found = P.create(want); complete(found); place(found, above); }
      if (found) link(o, r, found);
    }
  }
  // Markers and regions that would cover each other get a logic track of their own. FMOD lets the topmost one win,
  // so the upper row goes on the upper track, also when regions of two rows only touch.
  function lane(ctx, o, n) {
    function num(k) { var s = (n.set || []).filter(function (x) { return x.k === k; })[0]; return s && +s.v || 0; }
    var region = !!props(o).length, a = num('position'), b = a + num('length'), row = n.k.replace(/:[^:]*$/, '');
    if (!ctx.lanes) ctx.lanes = dests(ctx.event, 'markerTracks').map(function (t) {
      return { t: t, all: dests(t, 'markers').map(function (m) { return [m.position, m.position + (props(m).length ? m.length : 0), !!props(m).length]; }) };
    });
    var l = ctx.lanes.filter(function (x) {
      return x.all.every(function (m) { var gap = m[3] === row ? -1e-6 : 1e-4; return m[2] === region && (region ? a > m[1] + gap || b < m[0] - gap : Math.abs(a - m[0]) > 1e-4); });
    })[0];
    if (!l) { l = { t: ctx.event.addMarkerTrack(), all: [] }; ctx.lanes.push(l); }
    l.all.push([a, b, region, row]); link(o, 'markerTrack', l.t);
  }
  function folderFor(o, path) { // "Weapons/Swords" under the folder FMOD gives new objects of this type
    if (!o.folder) { // buses have no folders. "SFX/Steps" is a bus that goes into another one
      if (path.length && rels(o).output) o.output = path.reduce(function (up, name) {
        var b = dests(up, 'input').filter(function (x) { return x.entity === 'MixerGroup' && x.name === name; })[0];
        if (!b) { b = P.create('MixerGroup'); complete(b); b.name = name; b.output = up; }
        return b;
      }, P.workspace.mixer.masterBus);
      return;
    }
    path.forEach(function (name) {
      var next = dests(o.folder, 'items').filter(function (x) { return x.name === name && kinds(x.entity).indexOf('Folder') >= 0; })[0];
      if (!next) { next = P.create(/Event/.test(o.folder.entity) ? 'EventFolder' : o.folder.entity.replace(/^Master/, '')); next.name = name; next.folder = o.folder; }
      o.folder = next;
    });
  }
  function folderAt(path) { // the event folder with this path, if the project has it
    return path.reduce(function (f, name) { return f && dests(f, 'items').filter(function (x) { return x.entity === 'EventFolder' && x.name === name; })[0]; }, P.workspace.masterEventFolder) || null;
  }
  function folderPath(f) { var out = []; while (f && f.entity === 'EventFolder') { out.unshift(f.name); f = f.folder; } return out.join('/'); }
  function split(name) { var p = String(name).replace(/^\w+:\//, '').split('/').filter(function (x) { return x !== ''; }); return { name: p.pop() || '', path: p }; }

  // ---------- finding ----------
  function pathOf(o) { return o.getPath ? String(o.getPath()).replace(/^\w+:\//, '') : o.name; }
  function byName(type, name) { // events are found by their whole path. For the rest "jump" finds it in any folder, "SFX/jump" only there
    var s = split(name), full = s.path.concat(s.name).join('/');
    var all = M[type].findInstances().filter(function (x) { return x.entity === type && x.isValid && x.name === s.name; });
    var exact = all.filter(function (x) { return pathOf(x) === full; });
    return exact.length ? exact : s.path.length || type === 'Event' ? [] : all;
  }
  function anywhere(type, name) { // for rows that refer to something: "jump" or "Player/jump" is found in any folder
    var hits = byName(type, name), end = split(name); if (hits.length) return hits; end = end.path.concat(end.name).join('/');
    return M[type].findInstances().filter(function (x) { return x.entity === type && x.isValid && ('/' + pathOf(x)).slice(-end.length - 1) === '/' + end; });
  }
  function parameter(name) { var p = byName('ParameterPreset', name)[0]; return p ? p.parameter : null; }
  function linkTarget(type, name, event) { // things inside an event only count inside that event
    var t = concrete().filter(function (x) { return fits(x, type); }).sort(function (a, b) { return (b === type) - (a === type); }), i, j, hits, near = null, far = null;
    if (fits('GameParameter', type)) { hits = parameter(name); if (hits) return hits; }
    if (fits('AudioFile', type) && asset(name)) return asset(name);
    for (i = 0; i < t.length; i++) if (M[t[i]].properties.name !== undefined) {
      hits = anywhere(t[i], name);
      for (j = 0; j < hits.length; j++) {
        var e = eventOf(hits[j]), own = e && e.id !== hits[j].id;
        if (own ? event && e.id === event.id && !near : !far) { if (own) near = hits[j]; else far = hits[j]; }
      }
    }
    return near || far;
  }
  // A bus, bank or tag that a row names is made when it is not there yet. Events and snapshots have to exist: an empty one helps nobody.
  function maker(type) { return ['MixerGroup', 'MixerReturn', 'MixerVCA', 'Bank', 'Tag'].filter(function (t) { return M[t] && fits(t, type); })[0] || null; }
  function make(ctx, type, name) {
    var s = split(name), o = P.create(type); complete(o); o.name = s.name; folderFor(o, s.path); place(o, []); ctx.made.push(name); return o;
  }
  function range(g) { return g.minimum + ' to ' + (top(g, 0) ? g.maximum - 1 : g.maximum); }
  function hint(o) {
    if (o.entity === 'Event') { var n = o.groupTracks.length; return n + (n === 1 ? ' track' : ' tracks'); }
    if (o.entity === 'ParameterPreset') return labeled(o.parameter) ? o.parameter.enumerationLabels.join(', ') : range(o.parameter);
    return '';
  }
  // What a box can name: n: name, h: a few words about it, near: 2 selected in FMOD, 1 this event uses it, l: labels. The nearest come first.
  function choices(type, id) {
    var out = [], local = [], seen = {}, e = id ? alive(id) : null, uses = {}, now = {};
    if (type === 'Parameter' || fits('GameParameter', type) || fits('ParameterProxy', type)) type = 'ParameterPreset';
    if (e) {
      parts(e).forEach(function (p) { for (var r in rels(p)) if (!/^ui/.test(r)) dests(p, r).forEach(function (x) { uses[x.id] = 1; }); });
      dests(e, 'parameters').forEach(function (p) { if (p.preset) uses[p.preset.id] = 1; });
    }
    ['Events', 'Banks', ''].forEach(function (b) { try { var x = b ? studio.window.browserCurrent(b) : studio.window.browserCurrent(); if (x) now[x.id] = 1; } catch (err) { } });
    function add(list, o, name) {
      if (!name || seen[name] || e && o.id === e.id) return; seen[name] = 1; // an event cannot play itself
      list.push({ n: name, h: hint(o), near: now[o.id] ? 2 : uses[o.id] || o.entity === 'ParameterPreset' && uses[o.parameter.id] ? 1 : 0, l: o.entity === 'ParameterPreset' && labeled(o.parameter) ? o.parameter.enumerationLabels : undefined });
    }
    concrete().forEach(function (t) {
      if (!fits(t, type) || /Folder|^MasterTrack$/.test(t)) return;
      if (!chosenByName(t)) { if (e) M[t].findInstances({ searchContext: e }).forEach(function (o) { if (o.isValid) add(local, o, nameOf(o)); }); return; } // parts of an event: only its own
      M[t].findInstances().forEach(function (o) { if (o.isValid && o.name) add(out, o, pathOf(o) || o.name); }); // the Master Bus has an empty path
    });
    if (!out.length) out = local; // parts of an event are only offered when nothing else fits, such as the markers a Transition Region can go to
    if (fits('AudioFile', type)) M.AudioFile.findInstances().forEach(function (o) { if (o.isValid && o.assetPath) add(out, o, o.assetPath); });
    if (type === 'Plugin') M.Plugin.findInstances().forEach(function (o) { if (o.identifier) add(out, o, o.identifier); });
    return out.sort(function (a, b) { return b.near - a.near || (a.n.toLowerCase() < b.n.toLowerCase() ? -1 : 1); });
  }

  // ---------- audio files ----------
  function assetsDir() {
    var root = P.filePath.replace(/[^\/\\]*$/, ''), d = P.workspace.masterAssetFolder.assetDirectory;
    if (!d) return root + 'Assets';
    return /^([a-z]:|[\/\\])/i.test(d) ? d : root + d;
  }
  function asset(rel) { return P.workspace.masterAssetFolder.getAsset(rel) || null; }
  function importAsset(f) { // FMOD writes to the project when it reads a file again, so only when there is something new in it
    var rel = f.f, a = asset(rel);
    if (a && (f.new || f.length && Math.abs(a.length - f.length) > .002)) a.refreshAudio(); if (!a) a = P.importAudioFile(assetsDir().replace(/\\/g, '/').replace(/\/$/, '') + '/' + rel);
    if (!a || !(a.length > 0)) throw Error('FMOD could not read ' + rel);
    return a;
  }
  function usedOutside(event, rel) { var a = asset(rel); return !!a && dests(a, 'sounds').some(function (s) { var e = eventOf(s); return e && !(event && e.id === event.id); }); }
  function usedIn(event, rel) { var a = asset(rel); return !!a && dests(a, 'sounds').some(function (s) { var e = eventOf(s); return e && e.id === event.id; }); }

  // ---------- settings ----------
  function same(a, b) { return typeof a === 'number' && typeof b === 'number' ? Math.abs(a - b) < 1e-4 * Math.max(1, Math.abs(b)) : JSON.stringify(a) === JSON.stringify(b); }
  function convert(v, type) {
    if (/Bool/.test(type)) { if (/^(on|yes|true|1)$/i.test(v)) return true; if (/^(off|no|false|0)$/i.test(v)) return false; return undefined; }
    if (/List/.test(type)) return Array.isArray(v) ? v : String(v).split(',').map(function (x) { return x.trim(); }).filter(function (x) { return x; });
    if (/String|Utf8/.test(type)) return String(v);
    var n = typeof v === 'number' ? v : /^\s*[-+]?[\d.,]+\s*(db|st|s|hz|%|x)?\s*$/i.test(v) ? parseFloat(String(v).replace(',', '.')) : NaN;
    return isNaN(n) ? undefined : n;
  }
  // The whole project shares a parameter, and its other events and the game know a label by its number. So the ones that
  // are there keep their place and new ones go to the end. A label that was removed or renamed in FMOD does not come back.
  function labels(ctx, h, want, last, mem, where) {
    var m = more(h, want, last), all = m.all;
    if (m.kept && ctx.byHand.indexOf(where) < 0) ctx.byHand.push(where);
    if (!relabel(ctx, h, mem)) { ctx.problems.push(numbers(h)); return; }
    if (all.length) {
      if (h.parameterType !== P.parameterType.UserEnumeration) h.parameterType = P.parameterType.UserEnumeration;
      if (h.maximum !== all.length) h.maximum = all.length;
      if (!same(h.enumerationLabels, all)) h.enumerationLabels = all;
      if (!same(h.enumerationLabels, all)) ctx.problems.push('FMOD did not accept ' + want.join(', ') + ' for ' + where);
    }
    mem.set.enumerationLabels = all.concat((last || []).filter(function (x) { return all.indexOf(x) < 0; }));
  }
  function labeled(g) { return g.parameterType === P.parameterType.UserEnumeration; }
  function more(h, want, last) { // the labels there will be, the new ones, and if some were removed or renamed in FMOD
    var all = labeled(h) ? (h.enumerationLabels || []).slice() : [], before = last || [], added = [], kept = false;
    want.forEach(function (x) { if (all.indexOf(x) >= 0) return; if (before.indexOf(x) >= 0) kept = true; else { all.push(x); added.push(x); } });
    return { all: all, added: added, kept: kept };
  }
  // A parameter with a range only becomes one with labels when nobody can miss the range
  function relabel(ctx, g, mem) { return labeled(g) || ctx.job.made[g.id] || !users(g, ctx.event).length && (ours(g, mem) || g.parameterType === P.parameterType.User && g.minimum === 0 && g.maximum === 1); }
  function ours(g, mem) { return !!(mem && mem.set.range && same(mem.set.range, [g.minimum, g.maximum])); }
  function numbers(g) { return owner(g).name + ' has the range ' + range(g) + ' in FMOD, so it cannot have labels.'; }
  function owner(g) { return dests(g, 'presetOwner')[0] || g; }
  function users(g, event) { // the other events that have this parameter
    var out = [];
    M.ParameterProxy.findInstances().forEach(function (x) { var e = x.isValid && x.preset && x.preset.id === g.id && eventOf(x), p = e && pathOf(e); if (p && !(event && e.id === event.id) && out.indexOf(p) < 0) out.push(p); });
    return out;
  }
  // What an event needs from a parameter. labels: names. lo, hi: numbers in conditions. from, to: where instruments on its sheet start,
  // far: where the last one ends. Minimum and Maximum rows decide over the sheet.
  function ends(g, q, mine) { // where the sheet has to end. A sound that starts at the very end needs room, also on a parameter of somebody else
    return mine || q.to >= g.maximum ? Math.max(q.far, top(g, q.to)) : top(g, q.to);
  }
  function wider(g, n, fresh, mine) {
    var q = n.needs, a = g.minimum, b = g.maximum, typed = function (k) { return (n.set || []).some(function (s) { return s.k === k; }); };
    if (q.from !== undefined) {
      if (!typed('minimum')) a = fresh ? q.from : Math.min(a, q.from);
      if (!typed('maximum')) b = fresh ? ends(g, q, true) : Math.max(b, ends(g, q, mine));
    }
    if (q.lo !== undefined) { a = Math.min(a, q.lo); b = Math.max(b, top(g, q.hi)); }
    return [a, b];
  }
  function grow(ctx, g, n, mem) {
    if (!ctx.job.before[g.id]) ctx.job.before[g.id] = [g.minimum, g.maximum];
    if (n.needs.labels) labels(ctx, g, n.needs.labels, mem.set.enumerationLabels, mem, 'Labels');
    if (labeled(g)) return;
    var fresh = ctx.job.made[g.id] === 1, mine = fresh || ours(g, mem), r = wider(g, n, fresh, mine);
    if (r[1] !== g.maximum) { g.maximum = r[1]; if (mem.set.maximum !== undefined) mem.set.maximum = r[1]; }
    if (r[0] !== g.minimum) { g.minimum = r[0]; if (mem.set.minimum !== undefined) mem.set.minimum = r[0]; }
    if (fresh) ctx.job.made[g.id] = 2;
    if (mine) mem.set.range = [g.minimum, g.maximum];
  }
  function apply(ctx, n, s, objects, mem, isNew) {
    var last = mem.set[s.k], where = (s.l || s.k), k = s.k;
    if (VIA[k]) { // a setting for people, and an object of its own in FMOD
      if (convert(s.v, 'Double') === undefined) { ctx.problems.push(where + ' cannot be "' + s.v + '"'); return; }
      var way = through(VIA[k], objects);
      if (way && !way.m) { if (last !== undefined) { ctx.byHand.push(where); return; } way.m = way.on.addModulator(VIA[k].t, VIA[k].moves); }
      objects = way ? [way.m] : []; k = VIA[k].k;
    }
    var h = holder(objects, k);
    if (!h) { ctx.problems.push(where + ' does not exist on ' + (n.l || n.t)); return; }
    if (props(h)[k]) {
      var v = convert(s.v, props(h)[k].dataType);
      if (v === undefined) { ctx.problems.push(where + ' cannot be "' + s.v + '"'); return; }
      if (s.k === 'maximum' && h.parameterType === P.parameterType.UserEnumeration) return; // its labels decide
      if (s.k === 'maximum' && h.parameterType !== undefined) v = top(h, v);
      if (s.k === 'enumerationLabels') { labels(ctx, h, v, last, mem, where); return; }
      if (!isNew) {
        if (last === undefined && (s.auto || s.sheet && !s.free)) return; // made by hand before ReaFMOD: leave it
        if (last !== undefined && !s.free && !same(h[k], last)) { ctx.byHand.push(where); return; }
      }
      if (!same(h[k], v)) h[k] = v;
      if (!same(h[k], v)) ctx.problems.push('FMOD did not accept ' + s.v + ' for ' + where);
      mem.set[s.k] = h[k];
      return;
    }
    var want = rels(h)[s.k].destinationType, d = null;
    if (fits('ParameterProxy', want) && String(s.v).toLowerCase() !== 'timeline') d = proxy(ctx, ctx.event, s.v);
    else if (fits('Timeline', want)) d = ctx.event.timeline;
    else d = linkTarget(want, s.v, ctx.event);
    if (!d && !ctx.late) { ctx.later.push(function () { apply(ctx, n, s, objects, mem, isNew); }); return; } // maybe it is made further down
    if (!d && maker(want)) d = make(ctx, maker(want), s.v);
    if (!d) { ctx.problems.push('FMOD has no ' + where + ' called "' + s.v + '"'); return; }
    var now = dests(h, s.k).map(function (x) { return x.id; });
    if (!isNew && last !== undefined && now.indexOf(last) < 0) { ctx.byHand.push(where); return; }
    if (now.indexOf(d.id) < 0) {
      if (!one(rels(h)[s.k]) && last && last !== d.id) h.relationships[s.k].remove(alive(last));
      link(h, s.k, d);
    }
    mem.set[s.k] = d.id;
  }

  // Settings that FMOD keeps in a modulator
  var VIA = { seekSpeed: { t: 'SeekModulator', moves: 'cursorPosition', k: 'speedAscending' } };
  function through(way, objects) {
    var on = objects.filter(function (x) { return props(x)[way.moves] && rels(x).modulators; })[0];
    return on ? { on: on, m: dests(on, 'modulators').filter(function (x) { return x.entity === way.t && x.nameOfPropertyBeingModulated === way.moves; })[0] || null } : null;
  }

  // ---------- places on a parameter sheet ----------
  // "RPM = $region" gives n.on: {p, min, max, whole, names} as in a condition, and range: min and max are its ends, next: where the next
  // sound starts, cross: how far this one goes on into the next one, fade: how far the one before goes on into this one.
  // list: the labels of the parameter, or null when it has numbers. end: where its range ends.
  function spot(n, list, g, end) {
    var at = scale(list, n.on), odd = missing(at), from, to, typed = (n.set || []).filter(function (s) { return s.k === 'start'; })[0];
    if (odd !== null) return { odd: odd };
    if (list) { from = at[0]; to = at[1] + 1; } // every label has a space of its own
    else { from = Math.min(at[0], at[1]); to = n.on.range ? (g ? top(g, Math.max(at[0], at[1])) : Math.max(at[0], at[1])) : n.on.next !== undefined ? n.on.next : end; }
    if (typed && !isNaN(+typed.v)) from = +typed.v;
    if (!(to > from)) to = from + 1;
    return { from: from, to: to + (list ? 0 : n.on.cross || 0), free: false };
  }
  function placed(n, at) { // Position and Length, unless they have rows of their own
    var set = (n.set || []).slice(), has = function (k) { return set.some(function (s) { return s.k === k; }); };
    if (!has('start')) set.push({ k: 'start', v: at.from, l: 'Position', sheet: true, free: at.free });
    if (!has('length')) set.push({ k: 'length', v: at.to - at.from, l: 'Length', sheet: true, free: at.free });
    return set;
  }
  function loose(o, g, was, mem) { // nobody gave it a place on this sheet yet: it is somewhere else, or it covers all of it
    if (!o.parameter || !o.parameter.preset || o.parameter.preset.id !== g.id) return true;
    return mem.set.start === undefined && o.start <= was[0] + 1e-6 && o.start + o.length >= was[1] - 1e-6;
  }
  var FADES = [['fadeInCurve', 'fade', 'setFadeInCurve'], ['fadeOutCurve', 'cross', 'setFadeOutCurve']];
  function fadeOf(o, k) { var c = rels(o)[k] ? dests(o, k)[0] : null; return c ? Math.abs(c.endPoint.position - c.startPoint.position) : 0; }
  function shape(o) { return { fades: FADES.map(function (f) { return fadeOf(o, f[0]); }), start: o.start, length: o.length }; }
  function crossfade(ctx, n, o, at, mem, had) { // had: its shape before it got its place
    var there = same(o.start, at.from) && same(o.start + o.length, at.to), stays = same(o.start, had.start) && same(o.length, had.length), kept = false;
    FADES.forEach(function (f, i) {
      var want = n.on[f[1]] || 0, last = mem.set[f[0]];
      if (!rels(o)[f[0]] || last === undefined && !want) return;
      if (!there || !at.free && !same(had.fades[i], last || 0)) { kept = kept || !same(had.fades[i], want); return; } // changed by hand
      if (!stays || !same(had.fades[i], want)) o[f[2]](want); // a fade that is right keeps the curve somebody gave it
      mem.set[f[0]] = want;
    });
    if (kept && there) ctx.byHand.push('Crossfade');
  }

  function spread(o, placed) { // on a parameter sheet with no length given: go on to the end of the range
    var g = o.parameter && o.parameter.preset; if (!g) return;
    if (!placed) o.start = g.minimum;
    if (g.maximum > o.start) o.length = g.maximum - o.start;
  }

  // ---------- parameters ----------
  function makeParameter(ctx, name) {
    var g = parameter(name); if (g) return g;
    var o = P.create('ParameterPreset'), s = split(name); complete(o); o.name = s.name; folderFor(o, s.path);
    o.parameter.maximum = 1; ctx.made.push('parameter ' + name); ctx.job.made[o.parameter.id] = 1;
    return o.parameter;
  }
  function proxy(ctx, event, name) {
    var g = makeParameter(ctx, name), have = event.parameters.filter(function (x) { return x.entity === 'ParameterProxy' && x.preset && x.preset.id === g.id; })[0];
    if (have) return have;
    var o = P.create('ParameterProxy'); o.preset = g; place(o, [event]); return o;
  }
  function condition(text) { // "Section = 1", "RPM = 1000 to 3000"
    var m = /^\s*(.+?)\s*=\s*(.+?)(?:\s+to\s+(.+?))?\s*$/.exec(text);
    return m ? { p: m[1], min: m[2], max: m[3] === undefined ? m[2] : m[3] } : null;
  }
  function top(g, v) { return g.parameterType === P.parameterType.UserDiscrete || g.parameterType === P.parameterType.UserEnumeration ? v + 1 : v; } // FMOD keeps the maximum of a stepped or labeled parameter one above its last value; without that, the last value plays the one before it
  // Where the value of a condition is on its parameter: the number of a label, or the number itself. A text means that it is not there.
  function onScale(list, v, names) { var i = (list || []).indexOf(String(v)), x = i >= 0 ? i : names ? undefined : convert(v, 'Double'); return x === undefined || list && (x < 0 || x >= list.length) ? String(v) : x; }
  function scale(list, c) { var i = c.whole && list ? list.indexOf(c.whole) : -1; return i >= 0 ? [i, i] : [onScale(list, c.min, c.names), onScale(list, c.max, c.names)]; }
  function missing(at) { return typeof at[0] === 'string' ? at[0] : typeof at[1] === 'string' ? at[1] : null; }
  function typeFirst(set) { var first = function (s) { return s.k === 'parameterType' || s.k === 'enumerationLabels'; }; return (set || []).filter(first).concat((set || []).filter(function (s) { return !first(s); })); } // the range depends on it
  function inRange(g) { if (g.initialValue < g.minimum) g.initialValue = g.minimum; if (g.initialValue > g.maximum) g.initialValue = g.maximum; }
  function order(list) { // the order of rows does not matter: parameters come first, because conditions and sheets need their labels and range
    var first = function (n) { return n.t === 'ParameterProxy'; };
    return list.filter(first).concat(list.filter(function (n) { return !first(n); }));
  }

  // ---------- building ----------
  function remember(ctx, key, o) { var m = ctx.mem[key]; m = m && m.id === o.id ? m : {}; return ctx.out[key] = { id: o.id, set: m.set || {}, name: m.name }; }

  // Things inside an event that have the text of their row as name. Another text in the row, or another name in REAPER, renames them.
  function titled(n, to) { return !!n.r && !n.auto && !n.c && !to && n.t !== 'ParameterProxy' && !!n.n; }
  function inside(o, rel) { // is this file somewhere in this track or instrument?
    var a = asset(rel);
    return !!a && dests(a, 'sounds').some(function (s) {
      for (var i = 0; s && i < 12; i++) { if (s.id === o.id) return true; s = ['audioTrack', 'owner', 'scattererOwner'].map(function (r) { return rels(s)[r] ? dests(s, r)[0] : null; }).filter(function (x) { return x; })[0]; }
      return false;
    });
  }
  function own(ctx) { // the keys we remember in this event, and in ctx.keys the ones the rows ask for now
    if (!ctx.keys) { ctx.keys = {}; (function go(x) { ctx.keys[x.k] = 1; (x['in'] || []).forEach(go); })(ctx.root); ctx.own = Object.keys(ctx.mem).filter(function (k) { return k.indexOf(ctx.root.k + '/') === 0; }); }
    return ctx.own;
  }
  function rekey(ctx, from, to) { // with everything inside it and its sounds
    ctx.own = own(ctx).map(function (k) {
      if (k !== from && k.indexOf(from + '/') && k.indexOf(from + '|')) return k;
      var now = to + k.slice(from.length); ctx.mem[now] = ctx.mem[k]; delete ctx.mem[k]; if (ctx.drop) ctx.drop.push(k); return now;
    });
  }
  function recall(ctx, n, o) { // this instrument had another key: what we remember moves to the new one. The one that fits the instrument best counts
    var fit = function (k) { var set = ctx.mem[k].set || {}, sum = 0; for (var x in set) if (typeof set[x] === 'number') sum += same(o[x], set[x]) ? 1 : -1; return sum; };
    var all = own(ctx).filter(function (k) { return ctx.mem[k] && ctx.mem[k].id === o.id; }).sort(function (a, b) { return fit(b) - fit(a); });
    if (!all.length) return;
    if (ctx.keys[all[0]]) ctx.mem[n.k] = { id: o.id, set: JSON.parse(JSON.stringify(ctx.mem[all[0]].set || {})) }; else rekey(ctx, all[0], n.k);
    all.slice(1).forEach(function (k) { if (!ctx.keys[k]) { delete ctx.mem[k]; if (ctx.drop) ctx.drop.push(k); } });
  }
  // The row had another text: what it made then is the same thing, as long as these sounds are in it and nobody renamed it in FMOD.
  // What we remember about it moves to the new key.
  function moved(ctx, n) {
    var stem = n.k.slice(0, -n.n.length), list = filesOf(n), hit = null;
    if (n.k !== stem + n.n || !/:$/.test(stem) || !list.length) return null;
    own(ctx).some(function (k) {
      if (k.indexOf(stem) || ctx.keys[k] || !ctx.mem[k]) return false;
      var o = alive(ctx.mem[k].id);
      if (o && o.entity === n.t && !ctx.used[o.id] && k === stem + nameOf(o) && list.every(function (f) { return inside(o, f.f); })) hit = k;
      return !!hit;
    });
    if (!hit) return null;
    rekey(ctx, hit, n.k);
    ctx.mem[n.k].name = hit.slice(stem.length);
    return ctx.mem[n.k];
  }

  function visit(ctx, n, above) {
    if (/^auto:/.test(n.t)) return automation(ctx, n, above);
    if (M[n.t].properties.nameOfPropertyBeingModulated) return modulator(ctx, n, above);
    var root = !above.length, to = root ? null : aim(n.t), named = !root && titled(n, to), known = !ctx.fresh && (ctx.mem[n.k] || named && moved(ctx, n)), o = known ? alive(known.id) : null, isNew = false, extra = [], cond = null, label = n.n;
    if (known && !o && !root && !n.needs) { ctx.gone.push(n.n || n.l || n.t); ctx.out[n.k] = known; return; } // deleted by hand: stays deleted

    var g = null, type = M[n.t];
    if (type.properties.name === undefined && type.relationships.parameter && type.properties.minimum) { // a condition on a parameter
      cond = n.c || condition(n.n); if (!cond) { ctx.problems.push((n.l || n.t) + ' should look like: Surface = 2'); return; }
      g = makeParameter(ctx, cond.p); proxy(ctx, ctx.event, cond.p); label = undefined;
    } else if (n.t === 'ParameterProxy') { o = proxy(ctx, above[0], n.n); extra = parts(o.preset); label = undefined; }

    if (!o && root) {
      var hits = byName(n.t, n.n);
      if (hits.length > 1) { ctx.problems.push(n.t === 'Event' ? 'FMOD has ' + hits.length + ' events called ' + n.n + ' in the same folder. Rename one of them in FMOD.' : 'FMOD has ' + hits.length + ' called ' + n.n + '. Type the folder too, for example ' + pathOf(hits[0])); return; }
      o = hits[0] || null;
    }
    var aimed = null;
    if (to && !o) {
      label = undefined;
      if (to.to !== 'Plugin') {
        aimed = linkTarget(to.to, n.n, ctx.event);
        if (!aimed && !ctx.late) { ctx.later.push(function () { visit(ctx, n, above); }); return; } // maybe it is made further down
        if (!aimed && maker(to.to)) aimed = make(ctx, maker(to.to), n.n);
        if (!aimed) { ctx.problems.push('FMOD has nothing called "' + n.n + '" for ' + (n.l || n.t)); return; }
        if (aimed.entity === 'Event' && plays(ctx, aimed.id, ctx.event.id)) { ctx.problems.push(n.n + ' would play itself, so it was left out'); return; }
      }
    }
    if (!o && !root && !ctx.fresh) o = cond ? waits(above[0], n.t, g, ctx.used) : adopt(ctx, n, above[0], to, aimed);
    var from = !o && !root && !ctx.fresh ? sharing(ctx, n, above[0]) : null;
    if (!o && !root && !ctx.fresh && !from && allUsed(ctx, n)) return; // made by hand with other names, but the audio is already in there
    if (!o) {
      isNew = true;
      if (to && to.to === 'Plugin') {
        try { o = P.workspace.createPlugin(n.n); } catch (e) { o = null; }
        if (!o || o.entity !== n.t) { if (o) P.deleteObject(o); ctx.problems.push('FMOD has no ' + (n.l || n.t) + ' called "' + n.n + '"'); return; }
      } else if (from && n.t === 'SingleSound') { o = from[0]; o.relationships.owner.remove(o.owner); } // it leaves the playlist, with everything somebody set on it
      else o = P.create(n.t);
      complete(o); if (aimed) { link(o, to.r, aimed); if (aimed.entity === 'Event') ctx.job.edges.push([ctx.event.id, aimed.id]); }
      if (root) { var s = split(n.n); o.name = s.name; if (s.path.length) folderFor(o, s.path); }
      else if (label !== undefined && label !== '' && nameHolder(o)) nameHolder(o).name = label;
      if (g) o.parameter = g;
      if (rels(o).markerTrack && !dests(o, 'markerTrack').length && ctx.event && ctx.event.addMarkerTrack) lane(ctx, o, n);
      place(o, above); ctx.count++;
    }
    if (root) { ctx.event = o; ctx.fresh = isNew; }
    if (n.files && n.files.length) o = files(ctx, n, o, isNew, from);
    var mem = remember(ctx, n.k, o), mine = parts(o).concat(extra);
    ctx.used[o.id] = 1;
    if (named && nameHolder(o)) {
      if (!isNew && mem.name !== undefined && mem.name !== n.n) { if (nameOf(o) === mem.name) nameHolder(o).name = n.n; else if (nameOf(o) !== n.n) ctx.byHand.push('Name'); }
      if (nameOf(o) === n.n) mem.name = n.n;
    }
    if (cond) {
      var at = scale(labeled(g) ? g.enumerationLabels : null, cond), odd = missing(at);
      if (odd !== null) {
        if (isNew) ctx.problems.push(cond.p + ' has no label "' + odd + '" in FMOD.');
        return; // renamed there: a condition that was made earlier still has its number
      }
      if (!labeled(g) && top(g, at[1]) > g.maximum) g.maximum = top(g, at[1]);
      apply(ctx, n, { k: 'maximum', v: at[1], l: 'Condition' }, [o], mem, isNew); apply(ctx, n, { k: 'minimum', v: at[0], l: 'Condition' }, [o], mem, isNew);
    }
    var set = n.set, at = null, had = null;
    if (n.on && parameter(n.on.p)) {
      var sheet = parameter(n.on.p);
      at = spot(n, labeled(sheet) ? sheet.enumerationLabels : null, sheet, sheet.maximum);
      if (at.odd !== undefined) { if (isNew) ctx.problems.push(n.on.p + ' has no label "' + at.odd + '" in FMOD.'); at = null; }
      else { at.free = isNew || loose(o, sheet, ctx.job.before[sheet.id] || [sheet.minimum, sheet.maximum], mem); set = placed(n, at); had = shape(o); }
    }
    typeFirst(set).forEach(function (s) { apply(ctx, n, s, mine, mem, isNew); });
    if (at) crossfade(ctx, n, o, at, mem, had);
    if (n.needs) grow(ctx, o.preset, n, mem);
    if (isNew && !n.on && (n.set || []).some(function (s) { return s.k === 'parameter'; }) && !(n.set || []).some(function (s) { return s.k === 'length' && !s.auto; })) spread(o, n.set.some(function (s) { return s.k === 'start'; }));
    if (!n.set || !n.set.some(function (s) { return s.k === 'initialValue'; })) { if (o.entity === 'ParameterProxy' && o.preset) inRange(o.preset); if (o.entity === 'ParameterPreset') inRange(o.parameter); }
    var box = playlist(o, true);
    order(n['in'] || []).forEach(function (c) { visit(ctx, c, (box && box !== o && isSound(c.t) ? [box] : []).concat([o], above)); }); // the instruments in a Scatterer Instrument are in a playlist of its own
  }
  function isSound(t) { return !!M[t] && !!M[t].relationships.owner && !!M[t].relationships.audioTrack; }
  function adopt(ctx, n, parent, to, aimed) { // something with this name is already there
    if (n.files && n.files.length && n.auto) { // an instrument in this track that already plays one of these files
      var hit = dests(parent, 'modules').filter(function (m) {
        var all = playing(m), mine = all.filter(function (f) { return n.files.some(function (x) { return x.f === f; }); });
        // One playlist for several values: when it is ours, the first value keeps it and the others take their sounds out, see sharing()
        return mine.length && !ctx.used[m.id] && (familiar(ctx, m) || !all.some(function (f) { return mine.indexOf(f) < 0 && sibling(ctx, n, f); }));
      })[0] || null;
      if (hit) recall(ctx, n, hit);
      return hit;
    }
    var pool = [];
    parts(parent).forEach(function (p) { for (var r in rels(p)) if (!one(rels(p)[r]) && !/^ui/.test(r)) pool = pool.concat(dests(p, r)); });
    if (fits(n.t, 'Marker') || fits(n.t, 'Region')) dests(parent, 'markerTracks').forEach(function (t) { pool = pool.concat(dests(t, 'markers')); });
    pool = pool.filter(function (x) { return x.entity === n.t && !ctx.used[x.id]; });
    if (n.auto) { // the track that has most of these sounds. Are they all there, on several tracks? Then nothing is missing
      var list = filesOf(n), has = function (t) { return list.filter(function (f) { return inside(t, f.f); }).length; };
      var best = pool.reduce(function (a, t) { return a && has(a) >= has(t) ? a : t; }, null);
      return best && list.length && has(best) < list.length && allUsed(ctx, n) ? null : best;
    }
    if (to) return pool.filter(function (x) { var d = dests(x, to.r)[0]; return d && (aimed ? d.id === aimed.id : d.identifier === n.n); })[0] || null;
    return pool.filter(function (x) { return n.n !== undefined && nameOf(x) === n.n; })[0] || null;
  }
  function playing(m) { return sounds(m).filter(function (s) { return s.isValid && rels(s).audioFile && s.audioFile; }).map(function (s) { return s.audioFile.assetPath; }); }
  function familiar(ctx, o) { // did ReaFMOD make this, or find it earlier?
    if (!ctx.ids) { ctx.ids = {}; for (var k in ctx.mem) ctx.ids[ctx.mem[k].id] = 1; }
    return !!ctx.ids[o.id];
  }
  function sibling(ctx, n, file) { // does another instrument without a row, on the same track, get this sound?
    if (!ctx.wants) { ctx.wants = {}; (function go(x) { if (x.auto && x.files) x.files.forEach(function (f) { ctx.wants[trackOf(x) + '|' + f.f] = x.k; }); (x['in'] || []).forEach(go); })(ctx.root); }
    var k = ctx.wants[trackOf(n) + '|' + file]; return k !== undefined && k !== n.k;
  }
  function trackOf(n) { return n.k.replace(/\/auto(:.*)?$/, ''); }
  // A row was added that needs an instrument for every value, such as Surface = $track, after everything was rendered into one playlist.
  // These are the sounds that move out of it.
  function sharing(ctx, n, parent) {
    if (!n.auto || !n.files || !n.files.length || !parent) return null;
    var out = [];
    dests(parent, 'modules').forEach(function (m) {
      if (!ctx.used[m.id] || !familiar(ctx, m) || !playlist(m)) return;
      sounds(m).forEach(function (s) { if (rels(s).audioFile && s.audioFile && n.files.some(function (f) { return f.f === s.audioFile.assetPath; })) out.push(s); });
    });
    return out.length ? out : null;
  }
  function waits(parent, type, g, used) { // a condition for this parameter that is there already. Two of them would never both be true
    return (rels(parent).triggerConditions ? dests(parent, 'triggerConditions') : []).filter(function (x) { return x.entity === type && x.parameter && x.parameter.id === g.id && !used[x.id]; })[0] || null;
  }
  function filesOf(n) { var list = []; (function go(x) { list = list.concat(x.files || []); (x['in'] || []).forEach(go); })(n); return list; }
  function allUsed(ctx, n) {
    var list = filesOf(n);
    return list.length > 0 && list.every(function (f) { return usedIn(ctx.event, f.f); });
  }

  // ---------- instruments and their audio ----------
  function playlist(o, make) { // where the sounds of a Multi or Scatterer Instrument live
    if (rels(o).sounds) return o;
    if (!rels(o).sound) return null;
    if (!dests(o, 'sound').length && make) { var m = P.create('MultiSound'); o.sound = m; }
    return dests(o, 'sound')[0] || null;
  }
  function sounds(o) { var p = playlist(o); return p ? dests(p, 'sounds') : [o]; }
  function files(ctx, n, o, isNew, from) { // from: sounds that move here out of another playlist
    var list = n.files.map(function (f) { return { k: f.k, a: importAsset(f) }; }), box = playlist(o, true), longest = 0;
    if (!box && rels(o).audioFile && list.length > 1) { // one sound became several: turn the Single into a Multi, and keep it inside
      var multi = P.create('MultiSound'), track = o.audioTrack, sheet = o.parameter;
      o.relationships.audioTrack.remove(track); o.relationships.parameter.remove(sheet);
      multi.audioTrack = track; multi.parameter = sheet; multi.start = o.start; multi.length = o.length; o.owner = multi; box = multi;
      var old = ctx.mem[n.k]; if (old) { multi && (ctx.mem[n.k] = { id: multi.id, set: old.set }); }
      if (old && old.set.audioFile) list.forEach(function (f) { if (f.a.id === old.set.audioFile) ctx.mem[f.k] = { id: o.id, set: { audioFile: f.a.id } }; });
      o = multi;
    }
    if (!box && !rels(o).audioFile) return o; // Programmer, Event, Command: no audio of their own
    if (!box) {
      var mem = remember(ctx, n.k, o), cur = o.audioFile, f0 = list[0].a;
      if (isNew || !cur || mem.set.audioFile === cur.id) { if (!cur || cur.id !== f0.id) o.audioFile = f0; mem.set.audioFile = f0.id; ctx.mem[n.k] = mem; }
      else if (cur.id !== f0.id) ctx.byHand.push('Audio');
      ctx.length = f0.length;
      return o;
    }
    list.forEach(function (f) {
      var had = !ctx.fresh && ctx.mem[f.k], s = had ? alive(had.id) : null;
      longest = Math.max(longest, f.a.length);
      if (had && !s) { ctx.gone.push(f.a.assetPath); ctx.out[f.k] = had; return; } // removed from the playlist by hand
      if (!s) s = dests(box, 'sounds').filter(function (x) { return x.audioFile && x.audioFile.id === f.a.id; })[0];
      if (!s) s = (from || []).filter(function (x) { return x.audioFile.id === f.a.id && x.owner && x.owner.id !== box.id; })[0];
      if (s && s.owner && s.owner.id !== box.id && from) { s.relationships.owner.remove(s.owner); s.owner = box; }
      if (!s) { s = P.create('SingleSound'); s.audioFile = f.a; s.owner = box; }
      else if (had && had.set.audioFile !== f.a.id && s.audioFile && s.audioFile.id === had.set.audioFile) s.audioFile = f.a; // same sound, new file name
      ctx.out[f.k] = { id: s.id, set: { audioFile: f.a.id } };
    });
    return o;
  }

  function plain(s) { return String(s).toLowerCase().replace(/[^a-z0-9]/g, ''); }
  function settingOf(n, type) { // the setting of this type that an LFO, AHDSR or Random moves. Its name can mean more than one, see W.keys
    var want = (n.any || [n.n]).map(plain); if (fits(type, 'AutomatableObject')) for (var p in M[type].properties) if (want.indexOf(plain(p)) >= 0) return p;
    return null;
  }
  function target(n, above) { // the nearest one counts
    for (var i = 0; i < above.length; i++) { var p = parts(above[i]); for (var j = 0; j < p.length; j++) { var k = settingOf(n, p[j].entity); if (k) return { h: p[j], k: k }; } }
    return null;
  }
  function moving(h, type, k) { return dests(h, 'modulators').filter(function (x) { return x.entity === type && x.nameOfPropertyBeingModulated === k; })[0] || null; }
  function modulator(ctx, n, above) { // LFO, AHDSR, Random: the box names the setting it moves
    var to = target(n, above), h = to && to.h, key = to && to.k;
    if (!h) { ctx.problems.push((n.l || n.t) + ' cannot move "' + n.n + '" here'); return; }
    var known = !ctx.fresh && ctx.mem[n.k], o = known ? alive(known.id) : null, isNew = false;
    if (known && !o) { ctx.gone.push(n.l || n.t); ctx.out[n.k] = known; return; }
    if (!o) o = moving(h, n.t, key);
    if (!o) { o = h.addModulator(n.t, key); isNew = true; ctx.count++; }
    if (!o) { ctx.problems.push((n.l || n.t) + ' cannot move ' + n.n); return; }
    var mem = remember(ctx, n.k, o);
    (n.set || []).forEach(function (s) { apply(ctx, n, s, [o], mem, isNew); });
    (n['in'] || []).forEach(function (c) { visit(ctx, c, [o].concat(above)); });
  }

  function automation(ctx, n, above) {
    var key = n.t.slice(5), h = null;
    above.some(function (a) { return h = parts(a).filter(function (x) { return props(x)[key]; })[0]; });
    if (!h) { ctx.problems.push(n.l + ' does not fit here'); return; }
    var known = !ctx.fresh && ctx.mem[n.k]; if (known) { if (!alive(known.id)) ctx.gone.push(n.l); ctx.out[n.k] = known; return; }
    var had = !!parameter(n.n), g = ctx.event.parameters ? proxy(ctx, ctx.event, n.n).preset : makeParameter(ctx, n.n);
    if (!had && !ctx.event.parameters) g.isGlobal = true; // buses and VCAs are not part of an event
    var a = dests(h, 'automators').filter(function (x) { return x.nameOfPropertyBeingAutomated === key; })[0] || h.addAutomator(key);
    var c = dests(a, 'automationCurves').filter(function (x) { return x.parameter && x.parameter.id === g.id; })[0];
    if (!c) {
      c = a.addAutomationCurve(g); ctx.count++;
      c.addAutomationPoint(g.minimum, key === 'volume' ? -80 : h[key]); c.addAutomationPoint(g.maximum, key === 'volume' ? 0 : h[key]);
      if (!had && key === 'volume') g.initialValue = g.maximum; // a new volume parameter starts audible
    }
    ctx.out[n.k] = { id: c.id, set: {} };
  }

  // ---------- looking first ----------
  // The same walk as visit(), without changing anything. For every node:
  //   s: new, up (something in it will change), same, gone (removed in FMOD, stays out), ask (found twice)
  //   set: {setting: {l: label, from, to, isNew, auto}} that will change, kept: [labels of what was changed in FMOD and stays]
  //   audio: it has sounds that are there already. Only a render shows if they changed. more: how many sounds are new
  //   on: [tracks that already have these sounds, under another name], add: [new labels], has: [labels], used: [other events that get the change too], at: where an instrument starts that we did not put there
  function bad(ctx, row, short, text) { if (row && ctx.res.bad[row]) return; if (row) ctx.res.bad[row] = [short, text]; if (ctx.res.problems.indexOf(text) < 0) ctx.res.problems.push(text); }
  function shown(v) { return typeof v === 'number' ? +v.toFixed(3) : v; }

  function peek(ctx, n, above) {
    var root = !above.length, parent = root ? null : above[0].o, r = ctx.res.nodes[n.k] = { s: 'same' }, curve = /^auto:/.test(n.t), to = root || curve ? null : aim(n.t), named = !root && !curve && titled(n, to), known = root || parent ? ctx.mem[n.k] || named && moved(ctx, n) : null, o = known ? alive(known.id) : null, g = null, aimed = null, extra = [], at, odd = null;
    if (known && !o && !root && !n.needs) { r.s = 'gone'; return r; }
    if (curve) { if (!o) { r.s = 'new'; if (!parameter(n.n)) r.made = 1; } return r; }
    if (M[n.t].properties.nameOfPropertyBeingModulated) {
      var over = above.filter(function (a) { return holders(a.t).some(function (t) { return settingOf(n, t); }); })[0], at = over && over.o ? target(n, [over.o]) : null;
      if (!over) bad(ctx, n.r, 'not here', (n.l || n.t) + ' cannot move "' + n.n + '" here.');
    } else if (n.c) {
      g = parameter(n.c.p);
      at = scale(ctx.labels[n.c.p] || (g && labeled(g) ? g.enumerationLabels : null), n.c); odd = missing(at);
    } else if (n.t === 'ParameterProxy') {
      g = parameter(n.n); o = g && parent ? dests(parent, 'parameters').filter(function (x) { return x.entity === 'ParameterProxy' && x.preset && x.preset.id === g.id; })[0] || null : null;
      if (g) extra = parts(g).concat(owner(g)); else r.made = 1;
    } else if (to && to.to !== 'Plugin') {
      aimed = linkTarget(to.to, n.n, ctx.event);
      if (!aimed && !ctx.coming[String(n.n).replace(/^\w+:\//, '')]) { if (maker(to.to)) r.made = 1; else bad(ctx, n.r, 'not in FMOD', 'FMOD has nothing called "' + n.n + '" for ' + (n.l || n.t) + '.'); }
    }
    if (root) {
      var hits = o ? [o] : byName(n.t, n.n), s = split(n.n);
      if (hits.length > 1) { r.s = 'ask'; r.first = pathOf(hits[0]); r.path = s.path.concat(s.name).join('/'); bad(ctx, n.r, 'found twice', n.t === 'Event' ? 'FMOD has ' + hits.length + ' events called ' + n.n + ' in the same folder. Rename one of them in FMOD.' : 'FMOD has ' + hits.length + ' called ' + n.n + '. Type the folder too, for example ' + r.first + '.'); return r; }
      o = hits[0] || null; ctx.event = o; r.path = o ? pathOf(o) : s.path.concat(s.name).join('/');
      if (!o && n.t === 'Event' && !folderAt(s.path)) r.folder = true;
    } else if (!o && parent && n.c) o = g && waits(parent, n.t, g, ctx.used);
    else if (!o && parent && n.t !== 'ParameterProxy') {
      if (M[n.t].properties.nameOfPropertyBeingModulated) o = at && moving(at.h, n.t, at.k);
      else o = adopt(ctx, n, parent, to, aimed);
      if (!o && !sharing(ctx, n, parent) && allUsed(ctx, n)) { r.on = where(ctx, n); return r; } // made by hand with other names, but the audio is already in there
    }
    if (odd !== null && !o && String(odd).trim() !== '') bad(ctx, n.r, 'no label ' + odd, n.c.p + ' has no label "' + odd + '" in FMOD.');
    if (o) { r.id = o.id; ctx.used[o.id] = 1; } else r.s = 'new';
    if (g && n.t === 'ParameterProxy') r.has = labeled(g) ? g.enumerationLabels : null;
    var mem = o && ctx.mem[n.k] && ctx.mem[n.k].id === o.id ? ctx.mem[n.k] : { set: {} }, objects = (o ? parts(o) : []).concat(extra);
    if (named && o && mem.name !== undefined && mem.name !== n.n && nameOf(o) !== n.n) { if (nameOf(o) === mem.name) (r.set = r.set || {}).name = { l: 'Name', from: mem.name, to: n.n }; else (r.kept = r.kept || []).push('Name'); }
    if (n.files && o) {
      var box = playlist(o), have = box ? dests(box, 'sounds') : [o];
      n.files.forEach(function (f) {
        var m = ctx.mem[f.k];
        if (m && !alive(m.id)) return; // removed from the playlist by hand
        if (m || have.some(function (x) { return x.audioFile && x.audioFile.assetPath === f.f; })) r.audio = 1; else r.more = (r.more || 0) + 1;
      });
    }
    if (n.c && o && odd === null) at.forEach(function (v, i) { if (!same(o[i ? 'maximum' : 'minimum'], v)) differ(ctx, n, { k: i ? 'maximum' : 'minimum', v: v, l: 'Condition' }, [o], mem, r); });
    var set = n.set;
    if (n.on) {
      var sheet = parameter(n.on.p), list = ctx.labels[n.on.p] || (sheet && labeled(sheet) ? sheet.enumerationLabels : null), there = spot(n, list, sheet, (ctx.ranges[n.on.p] || (sheet ? [0, sheet.maximum] : [0, 1]))[1]);
      if (there.odd !== undefined) { if (!o && String(there.odd).trim() !== '') bad(ctx, (n.set.filter(function (s) { return s.k === 'parameter'; })[0] || {}).r || n.r, 'no label ' + there.odd, n.on.p + ' has no label "' + there.odd + '" in FMOD.'); }
      else {
        there.free = !o || !sheet || loose(o, sheet, [sheet.minimum, sheet.maximum], mem); set = placed(n, there);
        if (list) set.forEach(function (s) { if (s.sheet) s.names = list; });
        var mine = there.free || same(o.start, there.from) && same(o.start + o.length, there.to) || same(o.start, mem.set.start) && same(o.length, mem.set.length);
        if (o && mine) FADES.forEach(function (f) { // an instrument with a place of its own gets no crossfade
          var last = mem.set[f[0]] || 0, want = n.on[f[1]] || 0, now = fadeOf(o, f[0]), asks = mem.set[f[0]] !== undefined || want;
          if (asks && !there.free && !same(now, last)) { if (!same(now, want) && same(o.start, there.from) && !(r.kept && r.kept.indexOf('Crossfade') >= 0)) (r.kept = r.kept || []).push('Crossfade'); }
          else if (!same(last, want)) (r.set = r.set || {}).crossfade = { l: 'Crossfade', from: shown(last), to: shown(want) };
        });
      }
    }
    typeFirst(set).forEach(function (s) { differ(ctx, n, s, objects, mem, r); });
    if (r.set && r.set.crossfade && r.set.length) r.set.length.auto = true; // it is longer because of the crossfade
    if (n.files && !o && n.files.some(function (f) { return usedOutside(ctx.event, f.f); })) r.at = 0; // another event plays these files from their start, so they stay whole
    if (n.needs) wishes(ctx, n, g, mem, r);
    if (n.t === 'ParameterProxy' && g && (r.add || r.set)) { r.used = users(g, ctx.event).sort(); }
    var list2 = o && isSound(n.t) ? playlist(o) : null;
    order(n['in'] || []).forEach(function (c) {
      var x = peek(ctx, c, (list2 && list2 !== o && isSound(c.t) ? [{ o: list2, t: list2.entity }] : []).concat([{ o: o, t: n.t }], above));
      if (x.s === 'new' || x.s === 'up') r.inside = 1;
      if (x.audio) r.audio = 1;
    });
    if (r.s === 'same' && (r.set || r.more || r.add || r.inside)) r.s = 'up';
    return r;
  }

  function where(ctx, n) { // the tracks of this event that already have these sounds
    var list = filesOf(n);
    return dests(ctx.event, 'groupTracks').filter(function (t) { return list.some(function (f) { return inside(t, f.f); }); }).map(nameOf);
  }

  function differ(ctx, n, s, objects, mem, r) { // apply(), only looking
    var label = s.l || s.k, last = mem.set[s.k], k = s.k;
    if (VIA[k]) {
      var way = through(VIA[k], objects);
      if (convert(s.v, 'Double') === undefined) { bad(ctx, s.r, 'not a number', label + ' needs a number, and this gives "' + s.v + '".'); return; }
      if (r.s === 'new' || !way) return;
      if (!way.m) { if (last === undefined) change('', convert(s.v, 'Double')); else (r.kept = r.kept || []).push(label); return; }
      objects = [way.m]; k = VIA[k].k;
    }
    var h = holder(objects, k), type = holders(n.t).filter(function (t) { return M[t].properties[k] || M[t].relationships[k]; })[0], prop = h ? props(h)[k] : type && M[type].properties[k], rel = h ? rels(h)[k] : type && M[type].relationships[k];
    function change(from, to, isNew) { (r.set = r.set || {})[s.k] = { l: label, from: shown(from), to: shown(to), isNew: isNew || undefined, auto: s.auto }; }
    if (prop) {
      var v = convert(s.v, prop.dataType);
      if (v === undefined) { var yes = /Bool/.test(prop.dataType); bad(ctx, s.r, yes ? 'on or off' : 'not a number', label + (yes ? ' can be on or off' : ' needs a number') + ', and this gives "' + s.v + '".'); return; }
      if (s.k === 'enumerationLabels') { wish(ctx, n, h, v, last, mem, r, s.r); return; }
      if (!h || r.s === 'new' && n.t !== 'ParameterProxy') return;
      if (s.k === 'maximum' && h.parameterType !== undefined) { if (labeled(h)) return; v = top(h, v); }
      if (s.k === 'start' && last === undefined && !s.sheet) r.at = h[s.k];
      if (last === undefined && (s.auto || s.sheet && !s.free)) return;
      if (s.names) { if (s.k === 'start' && !same(h[s.k], v) && (s.free || same(h[s.k], last))) change(last === undefined ? '' : s.names[Math.round(h[s.k])] || '', s.names[v]); return; } // in labels, not in numbers
      if (last !== undefined && !s.free && !same(h[k], last)) { if (!same(h[k], v)) (r.kept = r.kept || []).push(label); return; }
      if (!same(h[k], v) && !(s.guess && Math.abs(h[k] - v) < .05)) change(h[k], v);
      return;
    }
    if (!rel || String(s.v).toLowerCase() === 'timeline') return;
    var want = rel.destinationType, d, isNew = false;
    if (fits('ParameterProxy', want)) { d = parameter(s.v); if (d && ctx.event) d = dests(ctx.event, 'parameters').filter(function (x) { return x.preset && x.preset.id === d.id; })[0]; isNew = !d; }
    else {
      d = linkTarget(want, s.v, ctx.event); isNew = !d;
      if (!d && !ctx.coming[s.v] && !maker(want)) { bad(ctx, s.r, 'not in FMOD', 'FMOD has no ' + label + ' called "' + s.v + '".'); return; }
    }
    var now = h ? dests(h, s.k) : [], ids = now.map(function (x) { return x.id; });
    if (r.s === 'new' || !h) { if (isNew) change('', s.v, true); return; }
    if (last !== undefined && ids.indexOf(last) < 0) { if (!d || ids.indexOf(d.id) < 0) (r.kept = r.kept || []).push(label); return; }
    if (!d || ids.indexOf(d.id) < 0) change(one(rel) && now[0] ? pathOf(now[0]) || now[0].name || '' : '', s.v, isNew);
  }

  function wish(ctx, n, g, want, last, mem, r, row) { // which labels will be new
    if (g && !relabel(ctx, g, mem)) { bad(ctx, row, 'has a range', numbers(g)); return; }
    var m = g ? more(g, want, last) : { all: want.slice(), added: want.slice() }, had = ctx.labels[n.n] || [];
    if (r.add) { m.added = r.add.concat(m.added.filter(function (x) { return r.add.indexOf(x) < 0; })); }
    if (m.kept && (r.kept || []).indexOf('Labels') < 0) (r.kept = r.kept || []).push('Labels');
    ctx.labels[n.n] = m.all.concat(had.filter(function (x) { return m.all.indexOf(x) < 0; }));
    if (m.added.length) r.add = m.added;
  }
  function wishes(ctx, n, g, mem, r) { // grow(), only looking
    var q = n.needs;
    if (q.labels) wish(ctx, n, g, q.labels, mem.set.enumerationLabels, mem, r, q.r);
    if (g && labeled(g) || ctx.labels[n.n]) return;
    var x = g ? wider(g, n, false, ours(g, mem)) : [q.from !== undefined ? q.from : Math.min(0, q.lo || 0), q.far !== undefined ? q.far : Math.max(1, q.hi || 0)];
    ctx.ranges[n.n] = r.range = x.slice();
    (n.set || []).forEach(function (s) { var v = +s.v; if (!isNaN(v) && s.k === 'minimum') r.range[0] = v; if (!isNaN(v) && s.k === 'maximum') r.range[1] = g ? top(g, v) : v; });
    if (!g) return;
    if (x[0] !== g.minimum || x[1] !== g.maximum) (r.set = r.set || {}).range = { l: 'Range', from: range(g), to: x[0] + ' to ' + (top(g, 0) ? x[1] - 1 : x[1]) };
  }

  // ---------- what REAPER calls ----------
  function check(job) { if (job.project !== P.filePath) throw Error('FMOD has another project open now'); }

  globalThis.__reafmod = {
    version: '__VERSION__', buf: {},
    put: function (k, i, s) { (this.buf[k] = this.buf[k] || [])[i] = s; return 'ok'; },
    call: function (name, k) { var s = this.buf[k].join(''); delete this.buf[k]; return JSON.stringify(this[name](JSON.parse(s))); },

    hello: function () {
      var w = P.workspace;
      return { project: P.filePath, id: w.id, assets: P.filePath ? assetsDir() : '', version: studio.version ? String(studio.version.productVersion || '') + '.' + (studio.version.majorVersion || '') + '.' + (studio.version.minorVersion || '') : '' };
    },

    // The + Add list: what fits inside this type, and its settings and links
    menu: function (job) {
      var X = job.type, all = concrete(), inside = [], set = [], links = [], hosts;
      if (X === '') return { inside: all.filter(function (t) { return M[t].relationships.folder && M[t].properties.name !== undefined || fits(t, 'MixerStrip') && M[t].relationships.output || t === 'MixerVCA'; }), set: [], links: [] };
      hosts = holders(X).slice();
      hosts.slice().forEach(function (h) {
        var R = M[h].relationships;
        for (var r in R) if (!one(R[r]) && R[r].destinationType === 'MarkerTrack') hosts.push('MarkerTrack');
      });
      hosts.forEach(function (h) {
        for (var r in M[h].relationships) {
          var d = M[h].relationships[r]; if (/^ui/.test(r)) continue;
          if (!one(d)) all.forEach(function (t) {
            if (inside.indexOf(t) >= 0 || !fits(t, d.destinationType) || chosenByName(t)) return; // named things are rows of their own
            for (var q in M[t].relationships) {
              if (M[t].relationships.audioTrack && !/^(audioTrack|owner|scattererOwner)$/.test(q)) continue; // instruments sit on tracks or in each other
               var b = M[t].relationships[q]; if (one(b) && String(b.isRequired) !== 'false' && fits(h, b.destinationType)) { inside.push(t); return; } }
          });
          if (!/^(folder|items|references|parentTrack|commandSounds|proxies|proxiedProperties|snapshotProperties|selector|eventSelector|selectables|masters|event|input)$/.test(r) && all.some(function (t) { return fits(t, d.destinationType) && (chosenByName(t) || t === 'ParameterProxy' || t === 'AudioFile' && one(d) || M[t].properties.name !== undefined && fits(t, 'TransitionDestination')); }) && !fits(h, d.destinationType) && !(aim(h) && aim(h).r === r) && !holds(h, d.destinationType) && !links.some(function (x) { return x[0] === r; })) links.push([r, d.destinationType, !!maker(d.destinationType)]);
        }
        for (var p in M[h].properties) if (!/^ui/.test(p) && !set.some(function (x) { return x[0] === p; })) set.push([p, M[h].properties[p].dataType, String(M[h].properties[p].defaultValue), fits(h, 'AutomatableObject') && /Double|Float/.test(M[h].properties[p].dataType) && !/^(start|length|position|derived)/.test(p)]);
      });
      if (X === 'ParameterProxy' || X === 'ParameterPreset') {
        inside = inside.filter(function (t) { return !M[t].relationships.preset && !M[t].relationships.parameter && !M[t].properties.nameOfPropertyBeingModulated; });
        set.forEach(function (s) { s[3] = false; });
        for (var v in VIA) set.push([v, 'Double', '0', false]);
      }
      if (fits(X, 'MixerStrip') && studio.version.productVersion === 2 && studio.version.majorVersion < 4) inside = inside.filter(function (t) { return t !== 'ProxyEffect'; }); // preset effects on buses came with 2.04
      if (fits(X, 'Snapshot')) { // the model says a snapshot can hold tracks and instruments, but FMOD Studio crashes on them
        inside = inside.filter(function (t) { return !M[t].relationships.audioTrack && !M[t].relationships.modules; });
        links = links.filter(function (l) { return l[0] !== 'banks'; });
      }
      return { inside: inside, set: set, links: links };
    },
    // What REAPER needs to know about each type to sort rows, markers and files
    types: function () {
      var out = {};
      concrete().forEach(function (t) {
        var R = M[t].relationships, f = {};
        if (R.markerTrack && String(R.markerTrack.isRequired) === 'true') f.logic = M[t].properties.length ? 'region' : 'marker';
        if (R.audioTrack) f.inst = true;
        if (R.sounds || R.sound) f.files = 'many'; else if (R.audioFile) f.files = 'one';
        if (f.inst && !f.files) for (var r in R) if (one(R[r]) && r !== 'customBindings' && fits('AudioFile', R[r].destinationType)) f.files = 'asks'; // Programmer Instrument: stands for the files, but holds none
        if (R.modules && R.mixerGroup) f.track = true;
        if (R.folder && M[t].properties.name !== undefined || fits(t, 'MixerStrip')) f.root = true;
        if (aim(t)) { f.aims = aim(t).to; if (maker(f.aims)) f.makes = true; }
        if (M[t].properties.nameOfPropertyBeingModulated) f.moves = true;
        for (var k in f) { out[t] = f; break; }
      });
      return out;
    },
    choices: function (job) { return choices(job.type, job.event); },
    folders: function () { // all event folders, and the one that is selected in FMOD's Events browser
      var all = M.EventFolder.findInstances().filter(function (f) { return f.isValid; }).map(folderPath).sort(), now = null, out = { all: all };
      try { now = studio.window.browserCurrent('Events'); } catch (e) { }
      if (now && now.entity === 'Event') now = now.folder;
      if (now && /EventFolder$/.test(now.entity)) out.selected = folderPath(now);
      return out;
    },

    // Dry run, changes nothing: what is new, what a row will change, what does not work. See peek()
    look: function (job) {
      check(job); var res = { events: {}, nodes: {}, problems: [], bad: {}, shared: [] }, coming = {};
      (function go(l) { l.forEach(function (x) { if (x.n && !(M[x.t] && aim(x.t))) { var s = split(x.n), p = s.path.concat(s.name); while (p.length) { coming[p.join('/')] = 1; p.shift(); } } go(x['in'] || []); }); })(job.nodes); // names that rows are about to make
      job.nodes.forEach(function (n) {
        if (!M[n.t]) return;
        var ctx = { root: n, mem: job.mem, res: res, coming: coming, used: {}, event: null, labels: {}, ranges: {}, job: { made: {}, before: {} } }, r = peek(ctx, n, []), o = ctx.event;
        res.events[n.k] = { state: r.s === 'ask' ? 'ask' : o ? 'old' : 'new', path: r.path, first: r.first, newFolder: r.folder };
        (function go(x) {
          (x.files || []).forEach(function (f) {
            var a = asset(f.f); if (!a) return;
            dests(a, 'sounds').forEach(function (s) { var e = eventOf(s); if (e && !(o && e.id === o.id) && res.shared.length < 50) res.shared.push([f.f, pathOf(e)]); });
          });
          (x['in'] || []).forEach(go);
        })(n);
      });
      return res;
    },

    build: function (job) {
      check(job); var res = { mem: {}, made: [], byHand: {}, gone: {}, problems: [], paths: {}, drop: [], count: 0 }, shared = { made: {}, before: {} };
      function safely(ctx, fn) { try { fn(); } catch (e) { ctx.problems.push((ctx.n.n || ctx.n.t) + ': ' + (e.message || e)); } }
      var all = job.nodes.map(function (n) {
        var ctx = { n: n, root: n, drop: res.drop, mem: job.mem, out: {}, made: res.made, byHand: [], gone: [], problems: [], used: {}, count: 0, fresh: false, event: null, later: [], late: false, job: shared };
        safely(ctx, function () { visit(ctx, n, []); }); return ctx;
      });
      all.forEach(function (ctx) { ctx.late = true; while (ctx.later.length) safely(ctx, ctx.later.shift()); }); // what had to wait for another row
      all.forEach(function (ctx) {
        var n = ctx.n;
        for (var k in ctx.out) res.mem[k] = ctx.out[k];
        res.count += ctx.count; res.problems = res.problems.concat(ctx.problems);
        if (ctx.byHand.length) res.byHand[n.n] = ctx.byHand; if (ctx.gone.length) res.gone[n.n] = ctx.gone;
        if (ctx.event) res.paths[n.k] = { id: ctx.event.id, path: pathOf(ctx.event), isNew: ctx.fresh };
      });
      return res;
    }
  };
  return 'ready';
})()
