// ReaFMOD, the part that runs inside FMOD Studio. REAPER sends it over the Script Server port.
//
// REAPER sends a tree of nodes, see P.pack in plan.lua:
//   {k: key, t: type, n: name, r: row, auto: made by us without a row,
//    files: [{k, n: its name in REAPER, f: its path in Assets, look() finds it, length}],
//    set: [{k: setting, v: value, l: label, auto, guess: known better after the render, names: words for the values 0, 1, …}],
//    c: {p: parameter, min, max, whole, names} of a condition, on: the same for an instrument on a parameter sheet, see place(),
//    needs: what the event needs from a parameter, see parameter(), free: nobody chose a folder for this parameter, in: [nodes]}
// and a memory {key: {id, set: {setting: value we wrote last}, name: the name we gave it, made: ReaFMOD made it}}. "parameter:Vehicles/RPM",
// and the same for a bus and a bank, is what this path in a box meant the last time, "parameter:*…" when nobody chose a folder. "…/file:step.wav" is the audio file of an event.
//
// Rules for changing an existing project:
//   1. What we made or used is found again by its id, so renaming or moving it in FMOD is fine.
//   2. A setting is only written if it still has the value we wrote last. Changed by hand = kept. The same goes for a name.
//   3. Something of ours that was deleted inside an event stays deleted.
//   4. Rows that put sounds somewhere else move them, with everything somebody set on them. Only what ReaFMOD put there moves.
//   5. What ReaFMOD made and is empty after that goes away: instruments, tracks, an Action Sheet. Nothing else is ever deleted, also not
//      what somebody made and a row uses.
//   6. What the whole project shares only grows: a parameter gets more labels or a wider range, never fewer or other ones.
//
// The same walk looks and builds. With ctx.look it changes nothing and only says for every node what a render would do:
//   s: new, up (something in it will change), same, gone (removed in FMOD, stays out), ask (found twice)
//   set: {setting: {l: label, from, to, isNew, auto: not worth telling}} that will change, kept: [labels of what was changed in FMOD and stays]
//   audio: it has sounds that are there already. Only a render shows if they changed. more: how many sounds are new
//   on: [tracks that already have these sounds, under another name], at: where an instrument starts that we did not put there,
//   or "ActionSheet" for an event that has its sounds on one, path: where a parameter is, span: [from, to] on a parameter sheet
//   made: the parameter is new, has: [labels], add: [new labels], range: [from, to], used: [other events that get the change too, without those of the rows], once for each parameter
(function () {
  var P = studio.project, M = P.model;

  // ---------- reading ----------
  function dests(o, r) { return o.relationships[r] ? o.relationships[r].destinations.slice() : []; }
  function alive(id) { // FMOD still returns objects that were deleted, so ask if they are valid
    var o; try { o = P.lookup(id); } catch (e) { return null; }
    return o && o.isValid ? o : null;
  }
  function body(o) { return o.entity === 'GroupTrack' ? o.mixerGroup : o; } // it has the name and the volume of a track
  function nameOf(o) { return body(o).name; }
  function pathOf(o) { return String(o.getPath()).replace(/^\w+:\//, '') || o.name; } // the Master Bus has an empty path
  function split(name) { var p = String(name).replace(/^\w+:\//, '').split('/').filter(function (x) { return x !== ''; }); return { name: p.pop() || '', path: p }; }
  function up(sound) { return sound.owner || sound.scattererOwner || sound.audioTrack; } // what an instrument sits in
  // An Action Sheet has one Multi Instrument on the Master track of the event, and that is its playlist. Its node stands for this playlist
  function actions(event) { var s = dests(event, 'parameters').filter(function (x) { return x.entity === 'ActionSheet' && x.modules; })[0]; return s ? s.modules : null; }
  function listed(o) { return !!o.parameter && o.parameter.entity === 'ActionSheet'; } // is it such a playlist?
  function top(sound) { // the instrument on a track or an Action Sheet that this sound is in, or the sound itself
    for (var p = up(sound); p && !/Track$/.test(p.entity) && !listed(p); p = up(sound)) sound = p;
    return sound;
  }
  function eventOf(sound) { while (up(sound)) sound = up(sound); return sound.event || null; }

  // Things of the whole project, found by their whole path
  var KINDS = { Event: ['Event'], parameter: ['ParameterPreset'], bus: ['MixerGroup', 'MixerPort', 'MixerMaster'], bank: ['Bank'], file: ['AudioFile'] };
  var FOLDERS = { Event: 'EventFolder', parameter: 'ParameterPresetFolder', bank: 'BankFolder' };
  function all(t) { return M[t].findInstances().filter(function (x) { return x.isValid && x.entity === t; }); }
  // Events come out of their folders. To list them by their type, FMOD loads all of them first, which is seconds in a big project.
  // One that is not loaded yet has a name and a path, but says that it is not valid
  function events() { var out = []; (function go(f) { dests(f, 'items').forEach(function (x) { if (x.entity === 'EventFolder') go(x); else if (x.entity === 'Event') out.push(x); }); })(P.workspace.masterEventFolder); return out; }
  function every(kind) { return kind === 'Event' ? events() : KINDS[kind].reduce(function (list, t) { return list.concat(all(t)); }, []); }
  var index = {}; // {kind: {name: [objects]}}, read once for every render, because a big project has thousands
  var common; // of all events in a render: the parameters it made, the ranges before it, the events, and the parameters whose other events are told
  function note(kind, o) { var n = kind === 'file' ? split(o.assetPath).name : o.name; if (index[kind]) (index[kind][n] = index[kind][n] || []).push(o); return o; }
  function called(kind, name) { // in any folder
    if (!index[kind]) { index[kind] = Object.create(null); every(kind).forEach(function (x) { note(kind, x); }); }
    return (index[kind][name] || []).filter(function (x) { return kind === 'Event' || x.isValid; });
  }
  function find(kind, name) { var s = split(name), full = s.path.concat(s.name).join('/'); return called(kind, s.name).filter(function (x) { return pathOf(x) === full; }); }
  // The parameter, bus or bank that a box says. When nothing is there any more, it is the one we found there before: somebody renamed or moved it.
  // free: nobody chose the folder, so one with this name in any other folder is the one
  function linked(ctx, kind, name, o, free) {
    var k = kind + ':' + (free ? '*' : '') + name;
    o = o || find(kind, name)[0] || ctx.mem[k] && alive(ctx.mem[k].id) || free && called(kind, split(name).name)[0];
    if (o) ctx.out[k] = { id: o.id, set: {} };
    return o || null;
  }
  function folderAt(path) { // the event folder with this path, if the project has it
    return path.reduce(function (f, name) { return f && dests(f, 'items').filter(function (x) { return x.entity === 'EventFolder' && x.name === name; })[0]; }, P.workspace.masterEventFolder) || null;
  }
  function folderPath(f) { var out = ''; while (f && /^(?!Master).*Folder$/.test(f.entity)) { out = f.name + '/' + out; f = f.folder; } return out; } // "Player/Steps/"

  // What a box can name, in the order of FMOD's browsers: n: name, or the whole path, folder: it is one, now: selected in FMOD, l: labels.
  // kind: one of KINDS, or the type of something that is in the event
  function choices(kind, id) {
    var out = [], seen = {}, e = id ? alive(id) : null, now = {};
    ['Events', 'Banks', ''].forEach(function (b) { try { var x = b ? studio.window.browserCurrent(b) : studio.window.browserCurrent(); if (x) now[x.id] = true; } catch (err) { } });
    function add(name, o, folder) {
      if (!name || seen[name] || e && o.id === e.id) return;
      seen[name] = 1;
      var parts = name.toLowerCase().split('/'), last = folder ? parts.splice(-2)[0] : parts.pop(), before = FOLDERS[kind] ? '0' : '1'; // folders come first
      var at = parts.map(function (x) { return before + x + '\u0001'; }).join('') + (folder ? '0' : '1') + last + '\u0001';
      out.push([at, { n: name, folder: folder, now: now[o.id], l: o.entity === 'ParameterPreset' && labeled(o.parameter) ? o.parameter.enumerationLabels : undefined }]);
    }
    if (FOLDERS[kind]) all(FOLDERS[kind]).forEach(function (f) { add(folderPath(f), f, true); });
    if (KINDS[kind]) every(kind).forEach(function (o) { add(pathOf(o), o); });
    else if (e) M[kind].findInstances({ searchContext: e }).forEach(function (o) { if (o.isValid) add(nameOf(o), o); });
    return out.sort(function (a, b) { return a[0] < b[0] ? -1 : 1; }).map(function (x) { return x[1]; });
  }

  // ---------- making ----------
  function intoFolder(o, path) { // "Weapons/Swords" under the folder FMOD gives new objects of this type
    path.forEach(function (name) {
      var next = dests(o.folder, 'items').filter(function (x) { return /Folder$/.test(x.entity) && x.name === name; })[0];
      if (!next) { next = P.create(o.folder.entity.replace(/^Master/, '')); next.name = name; next.folder = o.folder; }
      o.folder = next;
    });
    return o;
  }
  function makeBank(name) { var s = split(name), b = intoFolder(P.create('Bank'), s.path); b.name = s.name; return note('bank', b); }
  function makeBus(name) { // buses have no folders: "SFX/Steps" is a bus that goes into another one
    var s = split(name);
    return s.path.concat(s.name).reduce(function (into, name) {
      var b = dests(into, 'input').filter(function (x) { return x.entity === 'MixerGroup' && x.name === name; })[0];
      if (!b) { b = P.create('MixerGroup'); b.name = name; b.output = into; note('bus', b); }
      return b;
    }, P.workspace.mixer.masterBus);
  }
  // Markers and regions that would cover each other get a logic track of their own. FMOD lets the topmost one win,
  // so the upper row goes on the upper track, also when regions of two rows only touch.
  function lane(ctx, n, a, b) {
    var region = n.t === 'LoopRegion', row = n.k.replace(/:[^:]*$/, '');
    if (!ctx.lanes) ctx.lanes = dests(ctx.event, 'markerTracks').map(function (t) {
      return { t: t, all: dests(t, 'markers').map(function (m) { return [m.position, m.position + (m.length || 0), m.length !== undefined]; }) };
    });
    var l = ctx.lanes.filter(function (x) {
      return x.all.every(function (m) { var gap = m[3] === row ? -1e-6 : 1e-4; return m[2] === region && (region ? a > m[1] + gap || b < m[0] - gap : Math.abs(a - m[0]) > 1e-4); });
    })[0];
    if (!l) { l = { t: ctx.event.addMarkerTrack(), all: [] }; ctx.lanes.push(l); }
    l.all.push([a, b, region, row]);
    return l.t;
  }
  function attach(ctx, o, parent, sheet) { // onto a track, or into a playlist. FMOD keeps everything somebody set on it
    var was = o.owner || o.audioTrack; if (was) ctx.left[was.id] = was;
    if (o.owner) o.relationships.owner.remove(o.owner);
    if (o.audioTrack) o.relationships.audioTrack.remove(o.audioTrack);
    if (o.parameter) o.relationships.parameter.remove(o.parameter);
    if (parent.entity === 'GroupTrack') { o.audioTrack = parent; o.parameter = sheet; } else o.owner = parent;
  }
  function make(ctx, n, parent, at, from) { // at: the values of a condition, from: sounds that move here
    var e = ctx.event, v = {}, o;
    (n.set || []).forEach(function (s) { v[s.k] = s.v; });
    if (n.t === 'GroupTrack') return e.addGroupTrack(n.n);
    if (n.t === 'condition') return parent.addParameterCondition(ctx.params[n.c.p].g, at[0], at[1]);
    if (n.t === 'volume') return makeCurve(ctx, n, parent);
    if (n.t === 'NamedMarker') return lane(ctx, n, v.position, v.position).addNamedMarker(n.n, v.position);
    if (n.t === 'LoopRegion') return lane(ctx, n, v.position, v.position + v.length).addRegion(v.position, v.length, n.n, P.regionLoopMode.Looping);
    if (n.t === 'TempoMarker') { o = P.create('TempoMarker'); o.markerTrack = lane(ctx, n, v.position, v.position); o.timeline = e.timeline; return o; }
    if (n.t === 'ActionSheet') { o = P.create('ActionSheet'); o.event = e; return e.masterTrack.addSound(o, 'MultiSound', 0, 1); }
    if (n.t === 'SingleSound' && from.length) take(ctx, o = from[0], parent, sheetOf(ctx, n));
    else if (parent.entity === 'GroupTrack') o = parent.addSound(sheetOf(ctx, n), n.t, 0, 1);
    else { o = P.create(n.t); o.owner = parent; }
    if (n.n && !o.name) o.name = n.n;
    return o;
  }

  // ---------- audio files ----------
  function assetsDir() {
    var root = P.filePath.replace(/[^\/\\]*$/, ''), d = P.workspace.masterAssetFolder.assetDirectory;
    if (!d) return root + 'Assets';
    return /^([a-z]:|[\/\\])/i.test(d) ? d : root + d;
  }
  function asset(rel) { return P.workspace.masterAssetFolder.getAsset(rel) || null; }
  function importAsset(f) { // FMOD writes to the project when it reads a file again, so only when there is something new in it. f.new: written just now
    var a = asset(f.f);
    if (a && (f.new || f.length && Math.abs(a.length - f.length) > .002)) a.refreshAudio();
    if (!a) a = P.importAudioFile(assetsDir().replace(/\\/g, '/').replace(/\/$/, '') + '/' + f.f);
    if (!a || !(a.length > 0)) throw Error('FMOD cannot read ' + f.f);
    return a;
  }
  // Where a rendered file goes in Assets: into the folder of its event. A file that the event plays already stays where it is, also when
  // somebody renamed or moved it in FMOD: then it is the one we remember
  function home(ctx, name) {
    var e = ctx.event, had = ctx.mem[ctx.root.k + '/file:' + name], a = e && had && alive(had.id);
    if (!a || !inEvent(e, a.assetPath)) a = e && name.indexOf('/') < 0 ? called('file', name).filter(function (x) { return inEvent(e, x.assetPath); })[0] : null;
    if (a) return a.assetPath;
    return name.indexOf('/') < 0 ? split(e ? pathOf(e) : ctx.root.n).path.map(function (x) { return x.replace(/[<>:"|?*\\]|[. ]+$/g, '_') + '/'; }).join('') + name : name;
  }
  function users(rel) { var a = asset(rel); return a ? dests(a, 'sounds') : []; } // the instruments that play a file
  function inside(o, rel) { return users(rel).some(function (s) { while (s && s.id !== o.id) s = up(s); return !!s; }); } // is it somewhere in this track or instrument?
  function inEvent(event, rel) { return users(rel).some(function (s) { var e = eventOf(s); return !!e && e.id === event.id; }); }
  function elsewhere(event, rel) { return users(rel).map(eventOf).filter(function (e) { return e && !(event && e.id === event.id); }); }
  function filesOf(n) { var list = []; (function go(x) { list = list.concat(x.files || []); (x['in'] || []).forEach(go); })(n); return list; }
  function allUsed(ctx, n) { var list = filesOf(n); return !!ctx.event && list.length > 0 && list.every(function (f) { return inEvent(ctx.event, f.f); }); }

  function playlist(o) { return o.entity === 'SoundScatterer' ? o.sound : o.entity === 'MultiSound' ? o : null; } // where the sounds of an instrument are
  function sounds(o) { var p = playlist(o); return p ? dests(p, 'sounds') : [o]; }
  function pathsIn(o) { return sounds(o).filter(function (s) { return s.isValid && s.audioFile; }).map(function (s) { return s.audioFile.assetPath; }); }

  function fill(ctx, n, files, o, isNew, from) { // puts the files into an instrument. Returns the instrument, because a Single can become a Multi
    var list = files.map(function (f) { var a = importAsset(f); ctx.out[ctx.root.k + '/file:' + f.n] = { id: a.id, set: {} }; return { k: f.k, a: a }; }), box = playlist(o);
    if (!box && list.length > 1) { // one sound became several: a new Multi takes the place of the Single, and the Single goes in it
      var parent = up(o), multi = P.create('MultiSound'), old = ctx.mem[n.k], fades = FADES.map(function (f) { return fadeOf(o, f.curve); });
      ctx.ours[multi.id] = 1;
      attach(ctx, multi, parent, o.parameter);
      if (parent.entity === 'GroupTrack') { multi.start = o.start; multi.length = o.length; }
      FADES.forEach(function (f, i) { if (fades[i]) { multi[f.fn](fades[i]); o[f.fn](0); } });
      attach(ctx, o, multi);
      if (old) {
        list.forEach(function (f) { if (f.a.id === old.set.audioFile) ctx.mem[f.k] = { id: o.id, set: { audioFile: f.a.id } }; });
        ctx.mem[n.k] = { id: multi.id, set: old.set };
      }
      o = box = multi;
    }
    if (!box) {
      var mem = remember(ctx, n, o), cur = o.audioFile, a = list[0].a;
      if (isNew || !cur || mem.set.audioFile === cur.id) { if (!cur || cur.id !== a.id) o.audioFile = a; mem.set.audioFile = a.id; ctx.mem[n.k] = mem; }
      else if (cur.id !== a.id) ctx.byHand.push('Audio');
      return o;
    }
    function byFile(l) { var by = {}; l.forEach(function (x) { if (x.audioFile && !by[x.audioFile.id]) by[x.audioFile.id] = x; }); return by; }
    var inside = byFile(dests(box, 'sounds')), spare = byFile(from);
    list.forEach(function (f) {
      var had = !ctx.fresh && ctx.mem[f.k], s = had ? alive(had.id) : null;
      if (had && !s) { ctx.gone.push(f.a.assetPath); ctx.out[f.k] = had; return; } // removed from the playlist by hand
      if (!s) s = inside[f.a.id];
      if (!s) { s = spare[f.a.id]; if (s) take(ctx, s, box); }
      if (!s) { s = P.create('SingleSound'); s.audioFile = f.a; s.owner = box; ctx.ours[s.id] = 1; }
      else if (had && had.set.audioFile !== f.a.id && s.audioFile && s.audioFile.id === had.set.audioFile) { // same sound, new file name
        if (inside[had.set.audioFile] && inside[had.set.audioFile].id === s.id) delete inside[had.set.audioFile]; // FMOD gives a new object each time, so only the ids can be compared
        s.audioFile = f.a;
      }
      inside[f.a.id] = inside[f.a.id] || s;
      ctx.out[f.k] = { id: s.id, set: { audioFile: f.a.id }, made: ctx.ours[s.id] };
    });
    return o;
  }

  function take(ctx, s, parent, sheet) { // a sound out of another instrument. One that ReaFMOD made and that is empty now goes away
    var list = s.owner, was = list && (list.scattererOwner || list);
    forget(ctx, s.id); attach(ctx, s, parent, sheet);
    if (was && !listed(was) && ctx.ours[was.id] && !dests(list, 'sounds').length) { if (up(was)) ctx.left[up(was).id] = up(was); forget(ctx, was.id); P.deleteObject(was); }
  }
  function tidy(ctx) { // a track or an Action Sheet of ours that no row asks for any more, and that is empty because its sounds moved. Not when somebody did something with it
    for (var id in ctx.left) {
      var o = ctx.left[id], m = o.mixerGroup;
      if (!o.isValid || !ctx.ours[id] || ctx.used[id]) continue;
      if (m ? !dests(o, 'modules').length && dests(m.effectChain, 'effects').length < 2 && !dests(m, 'automators').length && m.volume === 0 : listed(o) && !dests(o, 'sounds').length) {
        forget(ctx, id); P.deleteObject(m ? o : o.parameter);
      }
    }
  }

  // ---------- settings ----------
  function same(a, b) { return typeof a === 'number' && typeof b === 'number' ? Math.abs(a - b) < 1e-4 * Math.max(1, Math.abs(b)) : JSON.stringify(a) === JSON.stringify(b); }
  function shown(v) { return typeof v === 'number' ? +v.toFixed(3) : v; }
  function bad(ctx, row, short, text) { if (row && !ctx.bad[row]) ctx.bad[row] = [short, text]; if (ctx.problems.indexOf(text) < 0) ctx.problems.push(text); }
  function keep(ctx, r, label) { r.kept = r.kept || []; if (r.kept.indexOf(label) < 0) { r.kept.push(label); ctx.byHand.push(label); } }
  function change(r, k, label, from, to, auto) { r.set = r.set || {}; return r.set[k] = { l: label, from: shown(from), to: shown(to), auto: auto }; }
  function word(s, v) { return s.names ? s.names[v] : v; }
  function set(ctx, r, o, mem, s, free) { // free: nobody else decided about it yet
    if (!o) return;
    var now = o[s.k], last = mem.set[s.k];
    if (!free && last === undefined && (s.auto || s.sheet)) return; // made by hand before ReaFMOD: leave it
    if (!free && last !== undefined && !same(now, last)) { if (!same(now, s.v)) keep(ctx, r, s.l); return; }
    if (!same(now, s.v) && !(ctx.look && s.guess && Math.abs(now - s.v) < .05)) {
      if (r.s !== 'new') change(r, s.k, s.l, word(s, now), word(s, s.v), s.auto);
      if (!ctx.look) o[s.k] = s.v;
    }
    if (ctx.look) return;
    if (!same(o[s.k], s.v)) bad(ctx, null, '', 'FMOD rejected the value ' + shown(s.v) + ' for ' + s.l + '.');
    mem.set[s.k] = o[s.k];
  }
  function connect(ctx, r, o, mem, s) { // the bus or the bank of an event. It is made when it is not there yet
    var bus = s.k === 'output', kind = bus ? 'bus' : 'bank', last = mem.set[s.k], d = linked(ctx, kind, s.v), now = !o ? [] : bus ? [o.mixerInput.output] : dests(o, 'banks');
    function has(id) { return now.some(function (x) { return x.id === id; }); }
    if (r.s !== 'new' && last !== undefined && !has(last)) { if (!d || !has(d.id)) keep(ctx, r, s.l); return; }
    if (!d || !has(d.id)) {
      if (!d || r.s !== 'new') change(r, s.k, s.l, now[0] && (bus || last !== undefined) ? pathOf(bus ? now[0] : alive(last)) : '', s.v).isNew = !d;
      if (ctx.look) return;
      if (!d) d = linked(ctx, kind, s.v, bus ? makeBus(s.v) : makeBank(s.v));
      if (bus) o.mixerInput.output = d;
      else { if (last !== undefined) o.relationships.banks.remove(alive(last)); o.relationships.banks.add(d); }
    }
    mem.set[s.k] = d.id;
  }

  // ---------- parameters ----------
  function labeled(g) { return g.parameterType === P.parameterType.UserEnumeration; }
  function step(g) { return g && g.parameterType === P.parameterType.UserDiscrete ? 1 : 0; } // FMOD keeps the maximum of a stepped parameter one above its last value
  function range(g, lo, hi) { return shown(lo) + ' to ' + shown(hi - step(g)); }
  function num(v) { return /^\s*[-+]?[\d.,]+\s*$/.test(v) ? Number(v.replace(',', '.')) : NaN; }
  function param(ctx, n) { var p = linked(ctx, 'parameter', n.n, null, n.free); return p ? p.parameter : null; }
  function makeParameter(ctx, n) {
    var s = split(n.n), g = P.workspace.addGameParameter({ name: s.name, type: P.parameterType.User, min: 0, max: 1 }), o = intoFolder(g.presetOwner, s.path);
    if (o.name !== s.name) o.name = s.name; // it was at the top level first, where this name can be taken
    linked(ctx, 'parameter', n.n, note('parameter', o), n.free); ctx.job.made[g.id] = 1;
    return g;
  }
  function proxy(event, g) { return dests(event, 'parameters').filter(function (x) { return x.preset && x.preset.id === g.id; })[0] || null; }
  function others(g, event, but) { // the other events that have this parameter. but: {id: these do not count}
    var out = [];
    dests(g, 'proxies').forEach(function (x) { var e = x.event, p = e && !(but && but[e.id]) && pathOf(e); if (p && !(event && e.id === event.id) && out.indexOf(p) < 0) out.push(p); });
    return out;
  }
  // The event gets the parameter, and the parameter gets what the event needs from it. n.needs: labels: names, lo and hi: numbers
  // in conditions, from and to: where instruments on its sheet start, far: where the last one ends.
  // Other events and the game know a label by its number, so the ones that are there keep their place and new ones go to the end.
  // A label that was removed or renamed in FMOD does not come back.
  function parameter(ctx, n, r) {
    var g = param(ctx, n), fresh = !g, name = split(n.n).name, q = n.needs, e = ctx.event, on = null, added = [], list = null, lo = 0, hi = 1;
    if (fresh) { r.made = 1; if (!ctx.look) g = makeParameter(ctx, n); } else r.path = pathOf(g.presetOwner);
    if (g && e) on = proxy(e, g);
    if (!on) { r.s = 'new'; if (!ctx.look) on = e.addGameParameter(g); }
    var mem = remember(ctx, n, on), last = mem.set.labels || [], mine = fresh || same(mem.set.range, [g.minimum, g.maximum]);
    if (!fresh) {
      lo = g.minimum; hi = g.maximum;
      if (labeled(g)) { r.has = g.enumerationLabels.slice(); list = r.has.slice(); }
      if (!ctx.job.was[g.id]) ctx.job.was[g.id] = [lo, hi];
    }
    if (q.labels && !list) { // a parameter with a range only becomes one with labels when nobody can miss the range
      var plain = fresh || g.parameterType === P.parameterType.User && lo === 0 && hi === 1;
      if (plain && (fresh || ctx.job.made[g.id]) || (plain || mine) && !others(g, e).length) list = [];
      else bad(ctx, q.r, 'Numbers only', name + ' has a numeric range in FMOD (' + range(g, lo, hi) + ') and cannot have labels.');
    }
    if (q.labels && list) {
      q.labels.forEach(function (x) { if (list.indexOf(x) >= 0) return; if (last.indexOf(x) >= 0) keep(ctx, r, 'Labels'); else { list.push(x); added.push(x); } });
      if (added.length) r.add = added;
      mem.set.labels = list.concat(last.filter(function (x) { return list.indexOf(x) < 0; }));
      if (!ctx.look && list.length) {
        if (!labeled(g)) g.parameterType = P.parameterType.UserEnumeration;
        if (g.maximum !== list.length) g.maximum = list.length;
        if (!same(g.enumerationLabels, list)) g.enumerationLabels = list;
        if (!same(g.enumerationLabels, list)) bad(ctx, null, '', 'FMOD rejected the labels ' + added.join(', ') + ' for ' + name + '.');
      }
    }
    if (!list) {
      if (q.from !== undefined) { // a sound that starts at the very end needs room, also on a parameter of somebody else
        var end = mine || q.to >= hi ? Math.max(q.far, q.to + step(g)) : q.to + step(g);
        var unset = fresh || mine && lo === 0 && hi === 1 && !others(g, e).length; // still what a new one starts with
        lo = unset ? q.from : Math.min(lo, q.from); hi = unset ? end : Math.max(hi, end);
      }
      if (q.lo !== undefined) { lo = Math.min(lo, q.lo); hi = Math.max(hi, q.hi + step(g)); }
      r.range = [lo, hi];
      if (!fresh && !(same(lo, g.minimum) && same(hi, g.maximum))) change(r, 'range', 'Range', range(g, g.minimum, g.maximum), range(g, lo, hi));
      if (!ctx.look) { if (hi !== g.maximum) g.maximum = hi; if (lo !== g.minimum) g.minimum = lo; if (mine) mem.set.range = [lo, hi]; }
    }
    if (!ctx.look) { if (g.initialValue < g.minimum) g.initialValue = g.minimum; if (g.initialValue > g.maximum) g.initialValue = g.maximum; }
    else if (g && (r.add || r.set) && !ctx.job.told[g.id]) { ctx.job.told[g.id] = 1; r.used = others(g, e, ctx.job.events).sort(); }
    ctx.params[n.n] = { g: g, list: list, lo: lo, hi: hi };
  }
  // Where a condition or a place is on its parameter: labels count from 0. missing: a label that is not there
  function spot(q, c) {
    var i = c.whole && q.list ? q.list.indexOf(c.whole) : -1, out = i >= 0 ? [i, i] : [c.min, c.max].map(function (v) {
      var i = q.list ? q.list.indexOf(v) : -1, x = i >= 0 ? i : c.names ? NaN : num(v);
      return isNaN(x) || q.list && (x < 0 || x >= q.list.length) ? v : x;
    });
    out.missing = out.filter(function (x) { return typeof x === 'string'; })[0];
    return out;
  }
  function noLabel(ctx, row, name, label) { if (label.trim()) bad(ctx, row, 'Unknown label', split(name).name + ' has no label "' + label + '" in FMOD.'); }

  function automator(track) { return dests(track.mixerGroup, 'automators').filter(function (x) { return x.nameOfPropertyBeingAutomated === 'volume'; })[0] || null; }
  function curve(ctx, n, track) { // the volume curve of a track for this parameter
    var g = param(ctx, n), a = g && automator(track);
    return a && dests(a, 'automationCurves').filter(function (x) { return x.parameter && x.parameter.id === g.id; })[0] || null;
  }
  function makeCurve(ctx, n, track) {
    var had = param(ctx, n), g = had || makeParameter(ctx, n);
    if (!proxy(ctx.event, g)) ctx.event.addGameParameter(g);
    var c = (automator(track) || track.mixerGroup.addAutomator('volume')).addAutomationCurve(g);
    c.addAutomationPoint(g.minimum, -80); c.addAutomationPoint(g.maximum, 0);
    if (!had) g.initialValue = g.maximum; // a new volume parameter starts audible
    return c;
  }

  // ---------- places on a parameter sheet ----------
  // n.on: {p, min, max, whole, names} as in a condition, or only p for all of the sheet. range: min and max are its ends, next: where
  // the next sound starts, cross: how far this one goes on into the next one, fade: how far the one before goes on into this one.
  var FADES = [{ curve: 'fadeInCurve', side: 'fade', fn: 'setFadeInCurve' }, { curve: 'fadeOutCurve', side: 'cross', fn: 'setFadeOutCurve' }];
  function fadeOf(o, k) { var c = dests(o, k)[0]; return c ? Math.abs(c.endPoint.position - c.startPoint.position) : 0; }
  function sheetOf(ctx, n) { return n.on ? proxy(ctx.event, ctx.params[n.on.p].g) : ctx.event.timeline; }
  // The track and the sheet of an instrument. parent: the node of its track or Action Sheet, into: the same in FMOD, from: it was
  // somewhere else, see adopt(). Returns true when it is there now, false when it was, and null when somebody put it on another sheet.
  function settle(ctx, n, r, o, mem, parent, into, from) {
    var g = n.on && ctx.params[n.on.p].g, want = parent.t === 'ActionSheet' ? 'actions' : n.on ? g ? g.id : '' : 'timeline';
    var now = !o ? '' : o.owner ? 'actions' : o.parameter.preset ? o.parameter.preset.id : 'timeline', last = mem.set.sheet, isNew = r.s === 'new';
    if (!isNew && !from) {
      if (now === want) { if (!ctx.look) mem.set.sheet = want; return false; }
      if (last !== undefined ? last !== now : want === 'timeline') { keep(ctx, r, 'Sheet'); return null; }
    }
    if (!isNew) {
      var was = o.owner ? 'Action Sheet' : o.parameter.preset ? o.parameter.preset.presetOwner.name : 'Timeline', track = o.audioTrack ? nameOf(o.audioTrack) : '';
      if (now !== want) change(r, 'sheet', 'Sheet', was, want === 'actions' ? 'Action Sheet' : n.on ? split(n.on.p).name : 'Timeline');
      if (from && track && parent.n && track !== parent.n) change(r, 'track', 'Audio Track', track, parent.n);
    }
    if (ctx.look) return isNew || now !== want;
    mem.set.sheet = want;
    if (want === 'actions') { if (!isNew) attach(ctx, o, into); return true; }
    if (from) attach(ctx, o, into, sheetOf(ctx, n)); else if (now !== want) o.parameter = sheetOf(ctx, n);
    if (!n.on) FADES.forEach(function (f) { if (mem.set[f.curve]) { o[f.fn](0); delete mem.set[f.curve]; } });
    return isNew || now !== want;
  }
  function place(ctx, n, r, o, mem, moves) {
    var on = n.on, q = ctx.params[on.p], isNew = r.s === 'new', from = q.list ? 0 : q.lo, to = q.list ? q.list.length : q.hi;
    if (on.min !== undefined) {
      var at = spot(q, on);
      if (at.missing !== undefined) { if (isNew) noLabel(ctx, on.r, on.p, at.missing); return; }
      from = Math.min(at[0], at[1]);
      if (q.list) to = Math.max(at[0], at[1]) + 1; // every label has a space of its own
      else if (on.range) to = Math.max(at[0], at[1]) + step(q.g);
      else if (on.next !== undefined) to = on.next;
      if (!(to > from)) to = from + 1;
      if (!q.list) to += on.cross || 0;
    }
    r.span = [from, to];
    if (!o) return;
    var was = q.g && ctx.job.was[q.g.id] || [q.lo, q.hi], had = { start: o.start, length: o.length, fades: FADES.map(function (f) { return fadeOf(o, f.curve); }) };
    var free = moves || mem.set.start === undefined && o.start <= was[0] + 1e-6 && o.start + o.length >= was[1] - 1e-6; // it covers all of the sheet, so nobody gave it a place yet
    var ours = free || same(o.start, from) && same(o.start + o.length, to) || same(o.start, mem.set.start) && same(o.length, mem.set.length);
    set(ctx, r, o, mem, { k: 'start', v: from, l: 'Position', sheet: true }, free);
    set(ctx, r, o, mem, { k: 'length', v: to - from, l: 'Length', sheet: true }, free);
    if (ours) FADES.forEach(function (f, i) { // an instrument with a place of its own gets no crossfade
      var want = on[f.side] || 0, last = mem.set[f.curve], now = had.fades[i];
      if (last === undefined && !want) return;
      if (!free && !same(now, last || 0)) { if (!same(now, want)) keep(ctx, r, 'Crossfade'); return; }
      if (!same(now, want) && !isNew) change(r, 'crossfade', 'Crossfade', now, want);
      if (ctx.look) return;
      if (!same(now, want) || !same(o.start, had.start) || !same(o.length, had.length)) o[f.fn](want); // a fade that is right keeps the curve somebody gave it
      mem.set[f.curve] = want;
    });
    var c = r.set || {};
    if (c.start && q.list) { c.start.from = q.list[Math.round(had.start)] || ''; c.start.to = q.list[from]; }
    if (c.start && moves) c.start.auto = true;
    if (c.length) c.length.auto = !!(q.list || moves || c.crossfade); // it only follows from the rest
  }

  // ---------- finding what is there ----------
  function remember(ctx, n, o) { var m = o && ctx.mem[n.k]; m = m && m.id === o.id ? m : {}; return ctx.out[n.k] = { id: o ? o.id : null, set: m.set || {}, name: m.name, made: o ? ctx.ours[o.id] : undefined }; }
  function named(n) { return !!n.r && !!n.n && n.t !== 'condition' && n.t !== 'volume'; } // another text in its row, or another name in REAPER, renames it
  function own(ctx) { // the keys we remember in this event. ctx.keys: the nodes that the rows ask for now, ctx.wants: which of them want a file
    if (!ctx.keys) {
      ctx.keys = {}; ctx.wants = {};
      (function go(x) { ctx.keys[x.k] = x; (x.files || []).forEach(function (f) { (ctx.wants[f.f] = ctx.wants[f.f] || []).push(x.k); }); (x['in'] || []).forEach(go); })(ctx.root);
      ctx.own = Object.keys(ctx.mem).filter(function (k) { return k.indexOf(ctx.root.k + '/') === 0; });
    }
    return ctx.own;
  }
  function forget(ctx, id) { ctx.own = own(ctx).filter(function (k) { if (ctx.mem[k].id !== id) return true; delete ctx.mem[k]; ctx.drop.push(k); return false; }); }
  function rekey(ctx, from, to) { // with everything inside it and its sounds
    ctx.own = own(ctx).map(function (k) {
      if (k !== from && k.indexOf(from + '/') && k.indexOf(from + '|')) return k;
      var now = to + k.slice(from.length); ctx.mem[now] = ctx.mem[k]; delete ctx.mem[k]; ctx.drop.push(k); return now;
    });
  }
  function recall(ctx, n, o) { // this instrument had another key: what we remember moves to the new one. The one that fits the instrument best counts
    var fit = function (k) { var v = ctx.mem[k].set || {}, sum = 0; for (var x in v) if (typeof v[x] === 'number') sum += same(o[x], v[x]) ? 1 : -1; return sum; };
    var all = own(ctx).filter(function (k) { return ctx.mem[k] && ctx.mem[k].id === o.id; }).sort(function (a, b) { return fit(b) - fit(a); });
    if (!all.length) return;
    if (ctx.keys[all[0]]) ctx.mem[n.k] = { id: o.id, set: JSON.parse(JSON.stringify(ctx.mem[all[0]].set || {})) }; else rekey(ctx, all[0], n.k);
    all.slice(1).forEach(function (k) { if (!ctx.keys[k]) { delete ctx.mem[k]; ctx.drop.push(k); } });
  }
  // The row had another text: what it made then is the same thing, as long as these sounds are in it. When somebody renamed it in FMOD,
  // it must have no others, because then it is not clear what the name is for. What we remember about it moves to the new key.
  function moved(ctx, n) {
    if (!named(n)) return null;
    var stem = n.k.slice(0, -n.n.length), list = filesOf(n), hit = null;
    if (n.k !== stem + n.n || !/:$/.test(stem) || !list.length) return null;
    own(ctx).some(function (k) {
      if (k.indexOf(stem) || ctx.keys[k] || !ctx.mem[k]) return false;
      var o = alive(ctx.mem[k].id);
      if (o && o.entity === n.t && !ctx.used[o.id] && list.every(function (f) { return inside(o, f.f); }) && (k === stem + nameOf(o) || !others_in(o, list))) hit = k;
      return !!hit;
    });
    if (!hit) return null;
    rekey(ctx, hit, n.k);
    ctx.mem[n.k].name = hit.slice(stem.length);
    return ctx.mem[n.k];
  }
  function adopt(ctx, n, parent) { // something like this is already there, made by hand or by an earlier row
    function free(x) { return !ctx.used[x.id]; }
    if (n.t === 'volume') return curve(ctx, n, parent);
    if (n.t === 'condition') { // two for one parameter would never both be true
      var g = ctx.params[n.c.p].g;
      return g && dests(parent, 'triggerConditions').filter(function (x) { return x.entity === 'ParameterCondition' && x.parameter && x.parameter.id === g.id && free(x); })[0] || null;
    }
    if (n.files) { var hit = instrument(ctx, n, parent); if (hit) { recall(ctx, n, hit); return hit; } }
    if (!parent) return null;
    if (n.t === 'ActionSheet') return actions(parent);
    var pool = n.t === 'GroupTrack' ? dests(parent, 'groupTracks') : parent.entity !== 'Event' ? dests(parent, parent.entity === 'GroupTrack' ? 'modules' : 'sounds') : dests(parent, 'markerTracks').reduce(function (l, t) { return l.concat(dests(t, 'markers')); }, []);
    pool = pool.filter(function (x) { return x.entity === n.t && free(x); });
    if (!n.auto) return pool.filter(function (x) { return n.n && nameOf(x) === n.n && !node(ctx, x) && !(n.files && pathsIn(x).some(function (f) { return others_want(ctx, n, f); })); })[0] || null;
    if (n.files) return null;
    // The track that has most of these sounds. Are they all there, on several tracks? Then nothing is missing
    var list = filesOf(n), has = function (t) { return list.filter(function (f) { return inside(t, f.f); }).length; };
    var best = pool.reduce(function (a, t) { return a && has(a) >= has(t) ? a : t; }, null);
    return best && list.length && has(best) < list.length && allUsed(ctx, n) ? null : best;
  }
  function familiar(ctx, o) { // did ReaFMOD make this, or find it earlier?
    if (!ctx.ids) { ctx.ids = {}; for (var k in ctx.mem) ctx.ids[ctx.mem[k].id] = 1; }
    return !!ctx.ids[o.id];
  }
  function node(ctx, o) { // the node this belongs to now, if the rows still ask for it
    var all = own(ctx), k = ctx.used[o.id] || all.filter(function (k) { return ctx.keys[k] && ctx.mem[k].id === o.id; })[0];
    return k ? ctx.keys[k] : null;
  }
  function others_in(o, files) { // does a track or an instrument have sounds that are not in this list?
    return (o.entity === 'GroupTrack' ? dests(o, 'modules') : [o]).some(function (m) { return pathsIn(m).some(function (p) { return !plays({ files: files }, p); }); });
  }
  function plays(n, file) { return n.files.some(function (f) { return f.f === file; }); }
  function others_want(ctx, n, file) { own(ctx); return (ctx.wants[file] || []).some(function (k) { return k !== n.k; }); }
  function here(event, rel) { return users(rel).filter(function (s) { var e = eventOf(s); return !!e && e.id === event.id; }); } // the sounds of this event that play a file
  // The instrument that has the sounds of this node: in its track, or one of ours that no row asks for any more, anywhere in the event
  function instrument(ctx, n, parent) {
    var seen = {}, hits = [];
    n.files.forEach(function (f) { here(ctx.event, f.f).forEach(function (s) {
      var m = top(s);
      if (seen[m.id] || ctx.used[m.id] || !n.auto && m.entity !== n.t) return;
      seen[m.id] = 1;
      var inTrack = !!parent && up(m).id === parent.id, all = sounds(m).filter(function (x) { return x.audioFile && !ctx.taken[x.id]; }).map(function (x) { return x.audioFile.assetPath; });
      var rest = all.filter(function (f) { return !plays(n, f); });
      if (familiar(ctx, m) ? node(ctx, m) || !inTrack && rest.length : !inTrack || rest.some(function (f) { return others_want(ctx, n, f); })) return;
      hits.push({ m: m, sum: (inTrack ? 1e6 : 0) + all.length - rest.length });
    }); });
    return hits.length ? hits.reduce(function (a, b) { return b.sum > a.sum ? b : a; }).m : null;
  }
  // The sounds for these files that ReaFMOD put into the event, and that move because the rows want them somewhere else now
  function loose(ctx, files) {
    var out = [];
    if (ctx.event && !ctx.fresh) files.forEach(function (f) {
      var s = here(ctx.event, f.f).filter(function (s) {
        var m = top(s), p = playlist(m), n = node(ctx, m);
        return !ctx.taken[s.id] && (s.id === m.id || p && s.owner && s.owner.id === p.id) && (ctx.ours[m.id] || ctx.ours[s.id]) && !(n && n.files && plays(n, f.f));
      })[0];
      if (s) out.push(s);
    });
    return out;
  }

  // ---------- the walk ----------
  function within(ctx, n, r, o) {
    (n['in'] || []).forEach(function (c) {
      var x = visit(ctx, c, o, n);
      if (x.s === 'new' || x.s === 'up') r.inside = 1;
      if (x.audio) r.audio = 1;
    });
    if (r.s === 'same' && (r.set || r.more || r.add || r.inside)) r.s = 'up';
    return r;
  }
  function timed(n) { return /Marker$|Region$/.test(n.t) || n.t === 'GroupTrack' && (!n['in'] || n['in'].some(function (m) { return m.t !== 'volume' && !m.on; })); } // is it on the Timeline?
  function there(mem, n) { // the event of a node, if FMOD has it
    var o = mem[n.k] && alive(mem[n.k].id);
    return o ? [o] : find('Event', n.n).map(function (x) { return alive(x.id); }).filter(function (x) { return x; });
  }
  function event(ctx, n) {
    var r = ctx.nodes[n.k] = { s: 'same' }, o = null, hits = there(ctx.mem, n), s = split(n.n), parts = n['in'] || [];
    r.path = hits[0] ? pathOf(hits[0]) : s.path.concat(s.name).join('/');
    if (hits.length > 1) { r.s = 'ask'; bad(ctx, n.r, 'Duplicate event', 'FMOD has ' + hits.length + ' events named ' + n.n + ' in the same folder. Rename one of them in FMOD Studio.'); return; }
    o = hits[0] || null;
    if (!o) {
      r.s = 'new'; r.folder = !folderAt(s.path);
      if (!ctx.look) { o = P.create('Event'); o.name = s.name; note('Event', intoFolder(o, s.path)); }
    }
    ctx.event = o; ctx.fresh = r.s === 'new'; r.id = o ? o.id : undefined;
    if (ctx.look) filesOf(n).forEach(function (f) { f.f = ctx.job.files[f.n] = ctx.job.files[f.n] || home(ctx, f.n); }); // the first event that plays a file decides
    var sheet = o && !ctx.fresh ? actions(o) : null;
    if (sheet && (filesOf(n).some(function (f) { return inside(sheet, f.f); }) || dests(sheet, 'sounds').length && !o.groupTracks.some(function (t) { return t.modules.length; }))) r.at = 'ActionSheet';
    var mem = remember(ctx, n, o);
    (n.set || []).forEach(function (s) { connect(ctx, r, o, mem, s); });
    if (!ctx.look) { // as in FMOD: an event that only has an Action Sheet shows no Timeline
      if (parts.some(timed)) { if (!o.timeline.isProxyEnabled) o.timeline.isProxyEnabled = true; }
      else if (ctx.fresh && parts.some(function (x) { return x.t === 'ActionSheet'; })) o.timeline.isProxyEnabled = false;
    }
    within(ctx, n, r, o);
    if (!ctx.look) tidy(ctx);
  }
  function visit(ctx, n, parent, above) { // parent: null when it is not there yet, so everything in it is new. above: the node of it
    var r = ctx.nodes[n.k] = { s: 'same' }, o = null, at = null, files = n.files, from = [], came = false;
    if (n.t === 'parameter') { parameter(ctx, n, r); return within(ctx, n, r, null); }
    var known = !ctx.fresh && ctx.event && (ctx.mem[n.k] || moved(ctx, n));
    if (known) {
      o = alive(known.id);
      if (!o) { r.s = 'gone'; ctx.gone.push(n.n || n.t); ctx.out[n.k] = known; return r; } // deleted by hand: stays deleted
    }
    if (!o && !ctx.fresh && (parent || files)) { o = adopt(ctx, n, parent); came = !!(o && files && !(parent && up(o).id === parent.id)); }
    if (o) ctx.used[o.id] = n.k;
    if (!ctx.fresh) {
      if (n.auto && files && parent) files = files.filter(function (f) { return !here(ctx.event, f.f).some(function (s) { var m = top(s); return !(o && m.id === o.id) && up(m).id === parent.id && !node(ctx, m); }); }); // no row says how they are arranged in this track, so they stay as they are
      if (n.auto && files && !files.length && !o) { r.audio = 1; return r; }
      if (files) { var have = o ? pathsIn(o) : []; from = loose(ctx, files.filter(function (f) { return have.indexOf(f.f) < 0; })); }
      if (!o && !from.length && allUsed(ctx, n) && (n.auto || !loose(ctx, filesOf(n)).length)) { // made by hand with other names, but the audio is already in there
        var list = filesOf(n), sheet = actions(ctx.event), has = function (t) { return list.some(function (f) { return inside(t, f.f); }); };
        r.on = dests(ctx.event, 'groupTracks').filter(has).map(nameOf).concat(sheet && has(sheet) ? ['Action Sheet'] : []);
        return r;
      }
      from.forEach(function (s) { ctx.taken[s.id] = 1; });
    }
    if (n.t === 'condition') {
      at = spot(ctx.params[n.c.p], n.c);
      if (at.missing !== undefined) { if (o) remember(ctx, n, o); else { r.s = 'new'; noLabel(ctx, n.r, n.c.p, at.missing); } return r; } // renamed in FMOD: a condition that is there still has its number
    }
    if (!o) { r.s = 'new'; if (!ctx.look) { o = make(ctx, n, parent, at, from); ctx.ours[o.id] = 1; } }
    var isNew = r.s === 'new';
    if (files && !ctx.look) o = fill(ctx, n, files, o, isNew, from);
    else if (files && o) {
      var had = pathsIn(o);
      files.forEach(function (f) { var m = ctx.mem[f.k]; if (m && !alive(m.id)) return; if (m || had.indexOf(f.f) >= 0) r.audio = 1; else r.more = (r.more || 0) + 1; });
    } else if (files && files.some(function (f) { return elsewhere(ctx.event, f.f).length; })) r.at = 0; // another event plays these files from their start, so they stay whole
    if (o) { r.id = o.id; ctx.used[o.id] = n.k; }
    if (n.t === 'volume') { var g = param(ctx, n); if (g) r.path = pathOf(g.presetOwner); }
    var mem = remember(ctx, n, o);
    if (named(n) && o) {
      if (!isNew && mem.name !== undefined && mem.name !== n.n && nameOf(o) !== n.n) {
        if (nameOf(o) !== mem.name) keep(ctx, r, 'Name');
        else { change(r, 'name', 'Name', mem.name, n.n); if (!ctx.look) body(o).name = n.n; }
      }
      if (nameOf(o) === n.n) mem.name = n.n;
    }
    if (at) [['maximum', at[1]], ['minimum', at[0]]].forEach(function (x) { set(ctx, r, o, mem, { k: x[0], v: x[1], l: 'Condition' }, isNew); });
    var moves = isNew;
    if (above.t === 'GroupTrack' && n.t !== 'volume' || above.t === 'ActionSheet') moves = settle(ctx, n, r, o, mem, above, parent, came);
    if (n.on && moves !== null) place(ctx, n, r, o, mem, moves);
    (n.set || []).forEach(function (s) {
      var where = s.k === 'start' || s.k === 'length';
      if (where && moves === null) return; // it is on another sheet
      if (s.k === 'start' && o && !moves && mem.set.start === undefined) r.at = o.start;
      set(ctx, r, o, mem, s, where ? moves : isNew);
    });
    return within(ctx, n, r, o);
  }
  function check(job) { if (job.project !== P.filePath) throw Error('A different project is open in FMOD Studio'); }
  function walk(job, look) {
    check(job);
    if (!job.more || !common) { index = {}; common = { made: {}, was: {}, events: {}, told: {} }; } // more: the next events of the same render
    var ours = {};
    for (var k in job.mem) if (job.mem[k].made) ours[job.mem[k].id] = 1;
    common.files = job.files = {}; // where new files go
    if (look) job.nodes.forEach(function (n) { var o = there(job.mem, n)[0]; if (o) common.events[o.id] = 1; });
    return job.nodes.map(function (n) {
      var ctx = { look: look, job: common, root: n, mem: job.mem, ours: ours, nodes: {}, out: {}, drop: [], used: {}, taken: {}, left: {}, params: {}, byHand: [], gone: [], problems: [], bad: {}, event: null, fresh: false };
      try { event(ctx, n); } catch (e) { ctx.problems.push(n.n + ': ' + (e.message || e)); }
      return ctx;
    });
  }

  // ---------- what REAPER calls ----------
  globalThis.__reafmod = {
    version: '__VERSION__', buf: {},
    put: function (k, i, s) { (this.buf[k] = this.buf[k] || [])[i] = s; return 'ok'; },
    call: function (name, k) { var s = this.buf[k].join(''); delete this.buf[k]; return JSON.stringify(this[name](JSON.parse(s))); },

    hello: function () { var v = studio.version; return { version: [v.productVersion, ('0' + v.majorVersion).slice(-2), ('0' + v.minorVersion).slice(-2)].join('.'), project: P.filePath, id: P.workspace.id, assets: P.filePath ? assetsDir() : '' }; },
    choices: function (job) { return choices(job.type, job.event); },

    look: function (job) { // what a render would do. bad: {row: [a few words, a sentence]}, shared: [[file, other event that plays it]], files: {file: its path in Assets}
      var res = { nodes: {}, problems: [], bad: {}, shared: [] };
      walk(job, true).forEach(function (ctx) {
        for (var k in ctx.nodes) res.nodes[k] = ctx.nodes[k];
        for (var row in ctx.bad) res.bad[row] = res.bad[row] || ctx.bad[row];
        ctx.problems.forEach(function (x) { if (res.problems.indexOf(x) < 0) res.problems.push(x); });
        filesOf(ctx.root).forEach(function (f) { elsewhere(ctx.event, f.f).forEach(function (e) { if (res.shared.length < 50) res.shared.push([f.f, pathOf(e)]); }); });
      });
      res.files = job.files;
      return res;
    },
    read: function (job) { check(job); job.files.forEach(function (f) { try { importAsset(f); } catch (e) { } }); return 1; }, // new files, before the build. It says so when one does not work
    build: function (job) { // does it. mem, drop: what to remember and what to forget, made: {event: is it new?}
      var res = { mem: {}, drop: [], made: {}, byHand: {}, gone: {}, problems: [] };
      walk(job, false).forEach(function (ctx) {
        for (var k in ctx.out) res.mem[k] = ctx.out[k];
        res.drop = res.drop.concat(ctx.drop); res.problems = res.problems.concat(ctx.problems);
        if (ctx.byHand.length) res.byHand[ctx.root.n] = ctx.byHand;
        if (ctx.gone.length) res.gone[ctx.root.n] = ctx.gone;
        if (ctx.event) res.made[ctx.root.k] = ctx.fresh;
      });
      return res;
    }
  };
  return 'ready';
})()
