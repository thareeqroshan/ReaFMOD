// ReaFMOD, the part that runs inside FMOD Studio. REAPER sends it over the Script Server port.
//
// It knows no FMOD object types by heart: what exists, which settings it has and what fits inside it
// is read from studio.project.model. That is what lets one builder make any kind of event.
//
// REAPER sends a tree of nodes:
//   {k: key, t: type, n: name, auto: made by us without a row, files: [{k, f: path in Assets}],
//    set: [{k: setting or link, v: value, l: label, auto}], in: [nodes]}
// and a memory {key: {id, set: {setting: value we wrote last}}}.
//
// Rules for changing an existing project:
//   1. An object we made is found again by its id, so renaming or moving it in FMOD is fine.
//   2. A setting is only written if it still has the value we wrote last. Changed by hand = kept.
//   3. Something of ours that was deleted inside an event stays deleted.
//   4. Nothing is ever deleted by ReaFMOD.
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
  function concrete() { var a = []; for (var t in M) if (M[t] && M[t].isAbstract === false && M[t].relationships) a.push(t); return a; }

  function needed(o, r) { // some links are only required when another one is empty: "!owner && !scattererOwner"
    var q = String(rels(o)[r].isRequired);
    if (q === 'true' || q === 'false') return q === 'true';
    return q.split('&&').every(function (x) { var m = /^\s*!(\w+)\s*$/.exec(x); return m ? !dests(o, m[1]).length : false; });
  }

  // The object plus the parts that belong only to it (a track and its mixer, an event and its timeline), nearest first.
  function parts(o) {
    var out = [o], seen = {}; seen[o.id] = 1;
    for (var i = 0; i < out.length; i++) for (var r in rels(out[i])) {
      if (!one(rels(out[i])[r]) || /^ui/.test(r)) continue;
      var d = dests(out[i], r)[0];
      if (!d || seen[d.id]) continue;
      for (var q in rels(d)) if (one(rels(d)[q]) && (dests(d, q)[0] || {}).id === out[i].id) { seen[d.id] = 1; out.push(d); break; }
    }
    return out;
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
      o = dests(o, 'audioTrack')[0] || dests(o, 'markerTrack')[0] || dests(o, 'owner')[0] || dests(o, 'scattererOwner')[0] || dests(o, 'event')[0];
    }
    return null;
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
  function folderFor(o, path) { // "Weapons/Swords" under the folder FMOD gives new objects of this type
    path.forEach(function (name) {
      var next = dests(o.folder, 'items').filter(function (x) { return x.name === name && kinds(x.entity).indexOf('Folder') >= 0; })[0];
      if (!next) { next = P.create(/Event/.test(o.folder.entity) ? 'EventFolder' : o.folder.entity.replace(/^Master/, '')); next.name = name; next.folder = o.folder; }
      o.folder = next;
    });
  }
  function split(name) { var p = String(name).split('/').filter(function (x) { return x !== ''; }); return { name: p.pop() || '', path: p }; }

  // ---------- finding ----------
  function pathOf(o) { return o.getPath ? String(o.getPath()).replace(/^\w+:\//, '') : o.name; }
  function byName(type, name) { // "jump" finds it in any folder, "SFX/jump" only there
    var s = split(name), full = s.path.concat(s.name).join('/');
    var all = M[type].findInstances().filter(function (x) { return x.entity === type && x.isValid && x.name === s.name; });
    var exact = all.filter(function (x) { return pathOf(x) === full; });
    return exact.length ? exact : s.path.length ? [] : all;
  }
  function parameter(name) { var p = byName('ParameterPreset', name)[0]; return p ? p.parameter : null; }
  function linkTarget(type, name) {
    var t = concrete().filter(function (x) { return fits(x, type); }), i, hit;
    if (fits('GameParameter', type)) { hit = parameter(name); if (hit) return hit; }
    if (type === 'AudioFile') return asset(name);
    for (i = 0; i < t.length; i++) if (M[t[i]].properties.name !== undefined) { hit = byName(t[i], name)[0]; if (hit) return hit; }
    return null;
  }
  function choices(type) {
    var out = [];
    concrete().forEach(function (t) { if (fits(t, type) && M[t].properties.name !== undefined && !/Folder/.test(t)) M[t].findInstances().forEach(function (o) { if (o.isValid && o.name) out.push(o.name); }); });
    if (fits('GameParameter', type) || type === 'Parameter') M.ParameterPreset.findInstances().forEach(function (o) { if (o.isValid) out.push(o.name); });
    return out.sort();
  }

  // ---------- audio files ----------
  function assetsDir() {
    var root = P.filePath.replace(/[^\/\\]*$/, ''), d = P.workspace.masterAssetFolder.assetDirectory;
    if (!d) return root + 'Assets';
    return /^([a-z]:|[\/\\])/i.test(d) ? d : root + d;
  }
  function asset(rel) { return P.workspace.masterAssetFolder.getAsset(rel) || null; }
  function importAsset(rel) {
    var a = asset(rel);
    if (a) a.refreshAudio(); else a = P.importAudioFile(assetsDir().replace(/\\/g, '/').replace(/\/$/, '') + '/' + rel);
    if (!a || !(a.length > 0)) throw Error('FMOD could not read ' + rel);
    return a;
  }
  function usedIn(event, rel) { var a = asset(rel); return !!a && dests(a, 'sounds').some(function (s) { var e = eventOf(s); return e && e.id === event.id; }); }

  // ---------- settings ----------
  function same(a, b) { return typeof a === 'number' && typeof b === 'number' ? Math.abs(a - b) < 1e-4 * Math.max(1, Math.abs(b)) : JSON.stringify(a) === JSON.stringify(b); }
  function convert(v, type) {
    if (/Bool/.test(type)) { if (/^(on|yes|true|1)$/i.test(v)) return true; if (/^(off|no|false|0)$/i.test(v)) return false; return undefined; }
    if (/String/.test(type)) return String(v);
    var n = typeof v === 'number' ? v : /^\s*[-+]?[\d.,]+\s*(db|st|s|hz|%|x)?\s*$/i.test(v) ? parseFloat(String(v).replace(',', '.')) : NaN;
    return isNaN(n) ? undefined : n;
  }
  function apply(ctx, n, s, objects, mem, isNew) {
    var h = objects.filter(function (x) { return props(x)[s.k] || (rels(x)[s.k] && !/^ui/.test(s.k)); })[0], last = mem.set[s.k], where = (s.l || s.k);
    if (!h) { ctx.problems.push(where + ' does not exist on ' + (n.l || n.t)); return; }
    if (props(h)[s.k]) {
      var v = convert(s.v, props(h)[s.k].dataType);
      if (v === undefined) { ctx.problems.push(where + ' cannot be "' + s.v + '"'); return; }
      if (!isNew) {
        if (last === undefined && s.auto) return; // made by hand before ReaFMOD: leave it
        if (last !== undefined && !same(h[s.k], last)) { ctx.byHand.push(where); return; }
      }
      if (!same(h[s.k], v)) h[s.k] = v;
      if (!same(h[s.k], v)) ctx.problems.push('FMOD did not accept ' + s.v + ' for ' + where);
      mem.set[s.k] = h[s.k];
      return;
    }
    var want = rels(h)[s.k].destinationType, d = null;
    if (fits('ParameterProxy', want) && String(s.v).toLowerCase() !== 'timeline') d = proxy(ctx, ctx.event, s.v);
    else if (fits('Timeline', want)) d = ctx.event.timeline;
    else d = linkTarget(want, s.v);
    if (!d) { ctx.problems.push('FMOD has no ' + where + ' called "' + s.v + '"'); return; }
    var now = dests(h, s.k).map(function (x) { return x.id; });
    if (!isNew && last !== undefined && now.indexOf(last) < 0) { ctx.byHand.push(where); return; }
    if (now.indexOf(d.id) < 0) {
      if (!one(rels(h)[s.k]) && last && last !== d.id) h.relationships[s.k].remove(alive(last));
      link(h, s.k, d);
    }
    mem.set[s.k] = d.id;
  }

  function spread(o) { // on a parameter sheet with no length given: cover the whole range
    var g = o.parameter && o.parameter.preset; if (g) { o.start = g.minimum; o.length = g.maximum - g.minimum; }
  }

  // ---------- parameters ----------
  function makeParameter(ctx, name) {
    var g = parameter(name); if (g) return g;
    var o = P.create('ParameterPreset'), s = split(name); complete(o); o.name = s.name; folderFor(o, s.path);
    o.parameter.maximum = 1; ctx.made.push('parameter ' + name);
    return o.parameter;
  }
  function proxy(ctx, event, name) {
    var g = makeParameter(ctx, name), have = event.parameters.filter(function (x) { return x.entity === 'ParameterProxy' && x.preset && x.preset.id === g.id; })[0];
    if (have) return have;
    var o = P.create('ParameterProxy'); o.preset = g; place(o, [event]); return o;
  }
  function condition(text) { // "Section = 1", "RPM = 1000 to 3000"
    var m = /^\s*(.+?)\s*=\s*(.+?)(?:\s+to\s+(.+?))?\s*$/.exec(text);
    return m ? { name: m[1], min: m[2], max: m[3] === undefined ? m[2] : m[3] } : null;
  }
  function onScale(g, v) { var i = (g.enumerationLabels || []).indexOf(v); return i >= 0 ? i : convert(v, 'Double'); }

  // ---------- building ----------
  function remember(ctx, key, o) { return ctx.out[key] = { id: o.id, set: (ctx.mem[key] && ctx.mem[key].id === o.id && ctx.mem[key].set) || {} }; }

  function visit(ctx, n, above) {
    if (/^auto:/.test(n.t)) return automation(ctx, n, above);
    var root = !above.length, known = !ctx.fresh && ctx.mem[n.k], o = known ? alive(known.id) : null, isNew = false, extra = [], cond = null, label = n.n;
    if (known && !o && !root) { ctx.gone.push(n.n || n.l || n.t); ctx.out[n.k] = known; return; } // deleted by hand: stays deleted

    var g = null, type = M[n.t];
    if (type.properties.name === undefined && type.relationships.parameter && type.properties.minimum) { // a condition on a parameter
      cond = condition(n.n); if (!cond) { ctx.problems.push((n.l || n.t) + ' should look like: Surface = 2'); return; }
      g = makeParameter(ctx, cond.name); proxy(ctx, ctx.event, cond.name); label = undefined;
    } else if (n.t === 'ParameterProxy') { o = proxy(ctx, above[0], n.n); extra = parts(o.preset); label = undefined; }

    if (!o && root) {
      var hits = byName(n.t, n.n);
      if (hits.length > 1) { ctx.problems.push('FMOD has ' + hits.length + ' events called ' + n.n + '. Type the folder too, for example ' + pathOf(hits[0])); return; }
      o = hits[0] || null;
    }
    if (!o && !root && !ctx.fresh) o = adopt(ctx, n, above[0]);
    if (!o && !root && !ctx.fresh && allUsed(ctx, n)) return; // made by hand with other names, but the audio is already in there
    if (!o) {
      isNew = true; o = P.create(n.t); complete(o);
      if (root) { var s = split(n.n); o.name = s.name; if (s.path.length) folderFor(o, s.path); }
      else if (label !== undefined && label !== '' && nameHolder(o)) nameHolder(o).name = label;
      if (g) o.parameter = g;
      place(o, above); ctx.count++;
    }
    if (root) { ctx.event = o; ctx.fresh = isNew; }
    if (n.files && n.files.length) o = files(ctx, n, o, isNew);
    var mem = remember(ctx, n.k, o), mine = parts(o).concat(extra);
    ctx.used[o.id] = 1;
    if (cond) {
      var lo = onScale(g, cond.min), hi = onScale(g, cond.max);
      if (g.parameterType !== P.parameterType.User && hi >= g.maximum && isNew) g.maximum = Math.max(g.maximum, hi);
      if (hi > g.maximum) g.maximum = hi;
      apply(ctx, n, { k: 'maximum', v: hi, l: 'Condition' }, [o], mem, isNew); apply(ctx, n, { k: 'minimum', v: lo, l: 'Condition' }, [o], mem, isNew);
    }
    (n.set || []).forEach(function (s) { apply(ctx, n, s, mine, mem, isNew); });
    if (isNew && (n.set || []).some(function (s) { return s.k === 'parameter'; }) && !(n.set || []).some(function (s) { return s.k === 'length' && !s.auto; })) spread(o); 
    (n['in'] || []).forEach(function (c) { visit(ctx, c, [o].concat(above)); });
  }
  function adopt(ctx, n, parent) { // something with this name is already there
    if (n.files && n.files.length && n.auto) { // an instrument in this track that already plays one of these files
      return dests(parent, 'modules').filter(function (m) { return n.files.some(function (f) { return sounds(m).some(function (s) { return s.audioFile && s.audioFile.assetPath === f.f; }); }); })[0] || null;
    }
    var pool = [];
    parts(parent).forEach(function (p) { for (var r in rels(p)) if (!one(rels(p)[r]) && !/^ui/.test(r)) pool = pool.concat(dests(p, r)); });
    if (fits(n.t, 'Marker') || fits(n.t, 'Region')) dests(parent, 'markerTracks').forEach(function (t) { pool = pool.concat(dests(t, 'markers')); });
    pool = pool.filter(function (x) { return x.entity === n.t && !ctx.used[x.id]; });
    if (n.auto) return pool[0] || null;
    return pool.filter(function (x) { return n.n !== undefined && nameOf(x) === n.n; })[0] || null;
  }
  function allUsed(ctx, n) {
    var list = []; (function go(x) { list = list.concat(x.files || []); (x['in'] || []).forEach(go); })(n);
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
  function files(ctx, n, o, isNew) {
    var list = n.files.map(function (f) { return { k: f.k, a: importAsset(f.f) }; }), box = playlist(o, true), longest = 0;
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
      if (!s) { s = P.create('SingleSound'); s.audioFile = f.a; s.owner = box; }
      else if (had && had.set.audioFile !== f.a.id && s.audioFile && s.audioFile.id === had.set.audioFile) s.audioFile = f.a; // same sound, new file name
      ctx.out[f.k] = { id: s.id, set: { audioFile: f.a.id } };
    });
    return o;
  }

  function automation(ctx, n, above) {
    var key = n.t.slice(5), h = null;
    above.some(function (a) { return h = parts(a).filter(function (x) { return props(x)[key]; })[0]; });
    if (!h) { ctx.problems.push(n.l + ' does not fit here'); return; }
    var known = !ctx.fresh && ctx.mem[n.k]; if (known) { if (!alive(known.id)) ctx.gone.push(n.l); ctx.out[n.k] = known; return; }
    var had = !!parameter(n.n), g = proxy(ctx, ctx.event, n.n).preset, a = dests(h, 'automators').filter(function (x) { return x.nameOfPropertyBeingAutomated === key; })[0] || h.addAutomator(key);
    var c = dests(a, 'automationCurves').filter(function (x) { return x.parameter && x.parameter.id === g.id; })[0];
    if (!c) {
      c = a.addAutomationCurve(g); ctx.count++;
      c.addAutomationPoint(g.minimum, key === 'volume' ? -80 : h[key]); c.addAutomationPoint(g.maximum, key === 'volume' ? 0 : h[key]);
      if (!had && key === 'volume') g.initialValue = g.maximum; // a new volume parameter starts audible
    }
    ctx.out[n.k] = { id: c.id, set: {} };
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
      var X = job.type, all = concrete(), inside = [], set = [], links = [], hosts = [X], i;
      if (X === '') return { inside: all.filter(function (t) { return M[t].relationships.folder && M[t].properties.name !== undefined || fits(t, 'MixerStrip') && M[t].relationships.output || t === 'MixerVCA'; }), set: [], links: [] };
      for (i = 0; i < hosts.length; i++) for (var r in M[hosts[i]].relationships) { // parts that every object of this type has
        var d = M[hosts[i]].relationships[r];
        if (!one(d) || /^ui/.test(r) || hosts.indexOf(d.destinationType) >= 0 || !M[d.destinationType] || M[d.destinationType].isAbstract) continue;
        var back = M[d.destinationType].relationships;
        for (var q in back) if (one(back[q]) && fits(hosts[i], back[q].destinationType) && String(d.isRequired) === 'true') { hosts.push(d.destinationType); break; }
      }
      hosts.slice().forEach(function (h) {
        var R = M[h].relationships;
        for (var r in R) if (!one(R[r]) && R[r].destinationType === 'MarkerTrack') hosts.push('MarkerTrack');
      });
      hosts.forEach(function (h) {
        for (var r in M[h].relationships) {
          var d = M[h].relationships[r]; if (/^ui/.test(r)) continue;
          if (!one(d)) all.forEach(function (t) {
            if (inside.indexOf(t) >= 0 || !fits(t, d.destinationType)) return;
            for (var q in M[t].relationships) { var b = M[t].relationships[q]; if (one(b) && String(b.isRequired) !== 'false' && fits(h, b.destinationType)) { inside.push(t); return; } }
          });
          links.push([r, d.destinationType, h]);
        }
        for (var p in M[h].properties) if (!/^ui/.test(p) && !set.some(function (x) { return x[0] === p; })) set.push([p, M[h].properties[p].dataType, M[h].properties[p].defaultValue, h]);
      });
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
        if (R.modules && R.mixerGroup) f.track = true;
        if (R.folder && M[t].properties.name !== undefined || fits(t, 'MixerStrip')) f.root = true;
        for (var k in f) { out[t] = f; break; }
      });
      return out;
    },
    choices: function (job) { return choices(job.type); },

    // Dry run: which events are new, which exist, what is missing. Changes nothing.
    look: function (job) {
      check(job); var res = { events: {}, problems: [], shared: [] };
      job.nodes.forEach(function (n) {
        var known = job.mem[n.k], o = known && alive(known.id), hits = o ? [o] : M[n.t] ? byName(n.t, n.n) : [];
        res.events[n.k] = { state: hits.length > 1 ? 'ask' : hits.length ? 'old' : 'new', path: hits.length === 1 ? pathOf(hits[0]) : split(n.n).path.concat(split(n.n).name).join('/'), first: hits.length > 1 ? pathOf(hits[0]) : undefined };
        (function go(x) {
          (x.files || []).forEach(function (f) {
            var a = asset(f.f); if (!a) return;
            dests(a, 'sounds').forEach(function (s) { var e = eventOf(s); if (e && !(o && e.id === o.id) && !(hits.length === 1 && e.id === hits[0].id) && res.shared.length < 50) res.shared.push([f.f, pathOf(e)]); });
          });
          (x.set || []).forEach(function (s) {
            if (!s.link || String(s.v).toLowerCase() === 'timeline' || fits('ParameterProxy', s.link)) return;
            if (!linkTarget(s.link, s.v)) { var m = 'FMOD has no ' + s.l + ' called "' + s.v + '"'; if (res.problems.indexOf(m) < 0) res.problems.push(m); }
          });
          (x['in'] || []).forEach(go);
        })(n);
      });
      return res;
    },

    build: function (job) {
      check(job); var res = { mem: {}, made: [], byHand: {}, gone: {}, problems: [], paths: {}, count: 0 };
      job.nodes.forEach(function (n) {
        var ctx = { mem: job.mem, out: {}, made: res.made, byHand: [], gone: [], problems: [], used: {}, count: 0, fresh: false, event: null };
        try { visit(ctx, n, []); } catch (e) { ctx.problems.push((n.n || n.t) + ': ' + (e.message || e)); }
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
