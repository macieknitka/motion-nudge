// Motion Nudge - ExtendScript host side (ES3).
// adjustMotion(dx, dy, dScale, dRot) changes Motion on every selected video clip:
//   dx, dy  : Position in sequence pixels (+x = right, +y = down)
//   dScale  : Scale in percent points
//   dRot    : Rotation in degrees (+ = clockwise)
//   dExp    : Lumetri Color Exposure change (added to the current value, kept within -5..+5)
// Keyframed parameters are changed at the playhead (a keyframe is added if needed).

// Motion property order: 0 Position, 1 Scale, 2 Scale Width, 3 Uniform Scale, 4 Rotation, 5 Anchor Point
var MN_POS = 0, MN_SCALE = 1, MN_SCALE_W = 2, MN_UNIFORM = 3, MN_ROT = 4;

function mn_motion(item) {
    var comps = item.components;
    if (!comps) return null;
    for (var c = 0; c < comps.numItems; c++) {
        if (comps[c].matchName === "AE.ADBE Motion") return comps[c].properties;
    }
    return null;
}

function mn_clipTimeAtPlayhead(seq, item) {
    var ph = seq.getPlayerPosition().seconds;
    if (ph < item.start.seconds || ph >= item.end.seconds) return null;
    var t = new Time();
    t.seconds = ph - item.start.seconds + item.inPoint.seconds;
    return t;
}

// change(v) receives the current value and returns the new one. Returns false if skipped.
function mn_apply(param, seq, item, change) {
    if (!param) return false;
    if (param.isTimeVarying()) {
        var t = mn_clipTimeAtPlayhead(seq, item);
        if (t === null) return false; // playhead is not over this clip
        var v = param.getValueAtTime(t);
        if (!param.keyExistsAtTime(t)) param.addKey(t);
        param.setValueAtKey(t, change(v), true);
    } else {
        param.setValue(change(param.getValue()), true);
    }
    return true;
}

// Lumetri Color > Basic Correction > Exposure
function mn_exposure(item) {
    var comps = item.components;
    if (!comps) return null;
    for (var c = 0; c < comps.numItems; c++) {
        var comp = comps[c];
        if (comp.displayName !== "Lumetri Color") continue;
        var props = comp.properties;
        for (var p = 0; p < props.numItems; p++) {
            if (props[p].displayName === "Exposure") return props[p];
        }
    }
    return null;
}

// Finds the track and index of a timeline clip (so it can be re-read after adding an effect)
function mn_locate(seq, item) {
    for (var t = 0; t < seq.videoTracks.numTracks; t++) {
        var clips = seq.videoTracks[t].clips;
        for (var c = 0; c < clips.numItems; c++) {
            if (clips[c].nodeId === item.nodeId) return { track: t, index: c };
        }
    }
    return null;
}

// Adds Lumetri Color to the clip using Premiere's QE API. Returns the refreshed clip, or null.
function mn_addLumetri(seq, item) {
    var loc = mn_locate(seq, item);
    if (!loc) return null;
    app.enableQE();
    var effect = qe.project.getVideoEffectByName("Lumetri Color");
    if (!effect) return null;
    var qeTrack = qe.project.getActiveSequence().getVideoTrackAt(loc.track);
    var startTicks = String(item.start.ticks);
    for (var i = 0; i < qeTrack.numItems; i++) {
        var qi = qeTrack.getItemAt(i);
        if (qi.type !== "Clip") continue;
        if (String(qi.start.ticks) === startTicks) {
            qi.addVideoEffect(effect);
            return seq.videoTracks[loc.track].clips[loc.index];
        }
    }
    return null;
}

function adjustMotion(dx, dy, dScale, dRot, dExp) {
    try {
        dx = Number(dx) || 0; dy = Number(dy) || 0;
        dScale = Number(dScale) || 0; dRot = Number(dRot) || 0;
        dExp = Number(dExp) || 0;
        var setExp = (dExp !== 0);
        var noLumetri = 0;
        var seq = app.project.activeSequence;
        if (!seq) return "ERR|No active sequence";
        var w = Number(seq.frameSizeHorizontal), h = Number(seq.frameSizeVertical);
        var sel = seq.getSelection();
        if (!sel || sel.length === 0) return "ERR|Select a clip in the timeline";

        var moved = 0;
        for (var i = 0; i < sel.length; i++) {
            var item = sel[i];
            if (item.mediaType && item.mediaType !== "Video") continue;
            var p = mn_motion(item);
            if (!p) continue;
            var ok = false;

            if (dx !== 0 || dy !== 0) {
                ok = mn_apply(p[MN_POS], seq, item, function (v) {
                    return [v[0] + dx / w, v[1] + dy / h];
                }) || ok;
            }
            if (dScale !== 0) {
                var clampAdd = function (v) { return Math.max(0, Number(v) + dScale); };
                ok = mn_apply(p[MN_SCALE], seq, item, clampAdd) || ok;
                // With "Uniform Scale" off, Scale is the height: change the width too
                var uniform = p.numItems > MN_UNIFORM ? p[MN_UNIFORM].getValue() : true;
                if (!uniform && p.numItems > MN_SCALE_W) mn_apply(p[MN_SCALE_W], seq, item, clampAdd);
            }
            if (dRot !== 0) {
                ok = mn_apply(p[MN_ROT], seq, item, function (v) { return Number(v) + dRot; }) || ok;
            }
            if (setExp) {
                var ex = mn_exposure(item);
                if (!ex) {                       // no Lumetri Color yet: add it, then look again
                    var fresh = mn_addLumetri(seq, item);
                    if (fresh) { item = fresh; ex = mn_exposure(item); }
                }
                if (ex) ok = mn_apply(ex, seq, item, function (v) {
                    return Math.max(-5, Math.min(5, Number(v) + dExp));
                }) || ok;
                else noLumetri++;
            }
            if (ok) moved++;
        }
        if (moved === 0) {
            if (noLumetri) return "ERR|Could not add Lumetri Color to the clip";
            return "ERR|Nothing changed (keyframed clip: put the playhead over it)";
        }
        var msg = "Adjusted " + moved + " clip" + (moved > 1 ? "s" : "");
        if (noLumetri) msg += " (" + noLumetri + " clip(s): could not add Lumetri Color)";
        return "OK|" + msg;
    } catch (e) {
        return "ERR|" + e.toString();
    }
}

// Kept for compatibility with older calls
function nudgeMotion(dx, dy) { return adjustMotion(dx, dy, 0, 0, 0); }
