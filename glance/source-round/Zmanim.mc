import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Background;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Math;

// FamCal's /day answer, boiled down to what the screen and Storage keep.
(:background)
module Zmanim {
    // A row's key index is its position here; Storage and the screen only carry the index.
    const KEYS = ["ALOT", "MISHEYAKIR", "NETZ", "SOF_SHMA_MGA", "SOF_SHMA_GRA", "SOF_TFILA", "CHATZOT",
        "MINCHA_GEDOLA", "MINCHA_KETANA", "PLAG_HALACHA_BERURA", "PLAG_YALKUT_YOSEF", "PLAG_GRA",
        "CANDLE_LIGHTING", "CANDLE_LIGHTING_NOT_BEFORE", "SHKIA", "TZEIT", "TZEIT_LECHUMRA",
        "SHABBAT_ENDS", "YOM_TOV_ENDS", "SHABBAT_YOM_TOV_ENDS", "CHATZOT_HALAYLA"] as Array<String>;

    // Candle lighting and the ends of Shabbat / Yom Tov: the rows that are a deadline, not a moment.
    function isWindow(idx as Number) as Boolean {
        return idx == 12 || idx == 13 || idx == 17 || idx == 18 || idx == 19;
    }

    function digits(s as String, from as Number, len as Number) as Number? {
        var n = 0;
        var chars = s.substring(from, from + len).toUtf8Array();
        if (chars.size() != len) { return null; }
        for (var i = 0; i < len; i++) {
            var c = chars[i];
            if (c < 48 || c > 57) { return null; }
            n = n * 10 + (c - 48);
        }
        return n;
    }

    // yyyy-MM-ddTHH:mm:ss+HH:MM (or Z) to Unix seconds; null for anything else.
    function isoToUnix(s) as Number? {
        if (!(s instanceof String)) { return null; }
        var str = s as String;
        var len = str.length();
        if (len != 20 && len != 25) { return null; }
        if (!"-".equals(str.substring(4, 5)) || !"-".equals(str.substring(7, 8))
            || !"T".equals(str.substring(10, 11)) || !":".equals(str.substring(13, 14))
            || !":".equals(str.substring(16, 17))) { return null; }
        var y = digits(str, 0, 4);
        var mo = digits(str, 5, 2);
        var d = digits(str, 8, 2);
        var h = digits(str, 11, 2);
        var mi = digits(str, 14, 2);
        var se = digits(str, 17, 2);
        if (y == null || mo == null || d == null || h == null || mi == null || se == null) { return null; }
        var offset = 0;
        if (len == 20) {
            if (!"Z".equals(str.substring(19, 20))) { return null; }
        } else {
            var sign = str.substring(19, 20);
            var oh = digits(str, 20, 2);
            var om = digits(str, 23, 2);
            if (oh == null || om == null || !":".equals(str.substring(22, 23))) { return null; }
            if (!"+".equals(sign) && !"-".equals(sign)) { return null; }
            offset = (oh * 3600 + om * 60) * ("-".equals(sign) ? -1 : 1);
        }
        // Gregorian.moment reads its fields as UTC, so the zone is taken off by hand.
        var m = Gregorian.moment({:year => y, :month => mo, :day => d, :hour => h, :minute => mi, :second => se});
        return m.value() - offset;
    }

    // "HH:MM" to seconds since midnight; null for anything else.
    function hhmmToSecs(s) as Number? {
        if (!(s instanceof String)) { return null; }
        var str = s as String;
        if (str.length() != 5 || !":".equals(str.substring(2, 3))) { return null; }
        var h = digits(str, 0, 2);
        var m = digits(str, 3, 2);
        if (h == null || m == null) { return null; }
        return h * 3600 + m * 60;
    }

    function keyIndex(key) as Number {
        for (var i = 0; i < KEYS.size(); i++) {
            if (KEYS[i].equals(key)) { return i; }
        }
        return -1;
    }

    // data["rows"] as [[idx, atUnix?, localSecs?], ...] in FamCal's order; null when nothing usable.
    function compact(data as Dictionary) as Array<Array>? {
        if (!(data instanceof Dictionary)) { return null; }
        var rows = data["rows"];
        if (!(rows instanceof Array)) { return null; }
        var out = [] as Array<Array>;
        for (var i = 0; i < rows.size(); i++) {
            var r = rows[i];
            if (!(r instanceof Dictionary)) { continue; }
            var key = r["key"];
            var idx = keyIndex(key);
            if (idx < 0) {
                Parasha.log("famcal unknown key " + key);
                continue;
            }
            out.add([idx, isoToUnix(r["at"]), hhmmToSecs(r["local"])] as Array);
        }
        return out.size() == 0 ? null : out;
    }

    function errorCode(data) as String? {
        if (!(data instanceof Dictionary)) { return null; }
        var e = (data as Dictionary)["error"];
        if (!(e instanceof Dictionary)) { return null; }
        var c = (e as Dictionary)["code"];
        return c instanceof String ? c as String : null;
    }

    // Radii in km: a town is chosen within TOWN_KM; a stored point day matches within MATCH_KM; a stored day shows within SHOW_KM.
    const TOWN_KM = 3.0d;
    const MATCH_KM = 2.0d;
    const SHOW_KM = 10.0d;

    // Equirectangular distance: plenty accurate over a few km.
    function distanceKm(lat1 as Double, lon1 as Double, lat2 as Double, lon2 as Double) as Double {
        var rad = Math.PI / 180.0d;
        var dLat = (lat2 - lat1) * rad;
        var dLon = (lon2 - lon1) * rad * Math.cos((lat1 + lat2) / 2.0d * rad).toDouble();
        return 6371.0d * Math.sqrt(dLat * dLat + dLon * dLon).toDouble();
    }

    // [slug or null, lat, lon]: the nearest FamCal town within TOWN_KM, else the point itself.
    function placeFor(lat as Double, lon as Double) as Array {
        var best = -1;
        var bestKm = TOWN_KM;
        for (var i = 0; i < ZmanimTowns.SLUGS.size(); i++) {
            var km = distanceKm(lat, lon, ZmanimTowns.LATS[i].toDouble(), ZmanimTowns.LONS[i].toDouble());
            if (km <= bestKm) {
                bestKm = km;
                best = i;
            }
        }
        if (best < 0) { return [null, lat, lon] as Array; }
        return [ZmanimTowns.SLUGS[best], ZmanimTowns.LATS[best].toDouble(), ZmanimTowns.LONS[best].toDouble()] as Array;
    }

    // Two towns match by slug, two points by distance; a town and a point never match.
    function matches(dayPlace as Array, want as Array) as Boolean {
        var a = dayPlace[0];
        var b = want[0];
        if (a != null || b != null) {
            return a != null && b != null && (a as String).equals(b);
        }
        return distanceKm(dayPlace[1] as Double, dayPlace[2] as Double, want[1] as Double, want[2] as Double) <= MATCH_KM;
    }

    function showable(dayPlace as Array, lat as Double, lon as Double) as Boolean {
        return distanceKm(dayPlace[1] as Double, dayPlace[2] as Double, lat, lon) <= SHOW_KM;
    }

    // Query for FamCal's /day: the town by name, else the point to 4 decimals.
    function params(place as Array, iso as String) as Dictionary<String, String> {
        if (place[0] != null) {
            return {"city" => place[0] as String, "date" => iso, "community" => "sephardi"} as Dictionary<String, String>;
        }
        return {"lat" => (place[1] as Double).format("%.4f"), "lon" => (place[2] as Double).format("%.4f"),
            "date" => iso, "community" => "sephardi"} as Dictionary<String, String>;
    }

    const BASE_URL = "https://zehayom.app/api/v1/";
    const STORE_KEY = "zm";
    const LOC_KEY = "loc";
    const DAYS_AHEAD = 6;
    const PER_RUN = 3;
    const BUDGET_MS = 20000;   // no new request after this much of the background job's 30 s

    // Calendar arithmetic at UTC noon, so a DST change never skips or repeats a day.
    function isoShift(iso as String, k as Number) as String {
        var noon = Gregorian.moment({:year => iso.substring(0, 4).toNumber(), :month => iso.substring(5, 7).toNumber(),
            :day => iso.substring(8, 10).toNumber(), :hour => 12});
        return Parasha.isoFromInfo(Gregorian.utcInfo(noon.add(new Time.Duration(k * 86400)), Time.FORMAT_SHORT));
    }

    function todayIso() as String {
        return Parasha.isoFromInfo(Gregorian.info(Time.now(), Time.FORMAT_SHORT));
    }

    // The latest moment among a day's rows; null when none has a time.
    function lastAt(rows as Array<Array>) as Number? {
        var last = null;
        for (var i = 0; i < rows.size(); i++) {
            var at = rows[i][1];
            if (at != null && (last == null || at > last)) { last = at; }
        }
        return last;
    }

    function find(days as Array, iso as String) as Array? {
        for (var i = 0; i < days.size(); i++) {
            if (iso.equals(days[i][0])) { return days[i] as Array; }
        }
        return null;
    }

    // Replaces the day with the same date, else inserts in date order.
    function put(days as Array, day as Array) as Array {
        var out = [] as Array;
        var placed = false;
        var rd = Parasha.rdFromIso(day[0] as String);
        for (var i = 0; i < days.size(); i++) {
            var d = days[i] as Array;
            var drd = Parasha.rdFromIso(d[0] as String);
            if (drd == rd) {
                out.add(day);
                placed = true;
            } else {
                if (!placed && drd > rd) {
                    out.add(day);
                    placed = true;
                }
                out.add(d);
            }
        }
        if (!placed) { out.add(day); }
        return out;
    }

    // Keeps yesterday until its last row has passed, today, and up to DAYS_AHEAD days on.
    function prune(days as Array, todayIso as String, nowSec as Number) as Array {
        var today = Parasha.rdFromIso(todayIso);
        var out = [] as Array;
        for (var i = 0; i < days.size(); i++) {
            var d = days[i] as Array;
            var rd = Parasha.rdFromIso(d[0] as String);
            if (rd < today - 1 || rd > today + DAYS_AHEAD) { continue; }
            if (rd == today - 1) {
                var last = lastAt(d[2] as Array<Array>);
                if (last == null || last <= nowSec) { continue; }
            }
            out.add(d);
        }
        return out;
    }

    // Days from today on with no stored day for this place, oldest first, at most PER_RUN.
    function toFetch(days as Array, want as Array, todayIso as String) as Array<String> {
        var out = [] as Array<String>;
        for (var k = 0; k <= DAYS_AHEAD && out.size() < PER_RUN; k++) {
            var iso = isoShift(todayIso, k);
            var d = find(days, iso);
            if (d == null || !matches(d[1] as Array, want)) { out.add(iso); }
        }
        return out;
    }

    function missingSoon(days as Array, want as Array, todayIso as String) as Boolean {
        for (var k = 0; k <= 1; k++) {
            var d = find(days, isoShift(todayIso, k));
            if (d == null || !matches(d[1] as Array, want)) { return true; }
        }
        return false;
    }

    // The row with the smallest time after now; list order does not matter.
    function nextIndex(rows as Array<Array>, nowSec as Number) as Number? {
        var best = null;
        var bestAt = 0;
        for (var i = 0; i < rows.size(); i++) {
            var at = rows[i][1];
            if (at != null && at > nowSec && (best == null || at < bestAt)) {
                best = i;
                bestAt = at;
            }
        }
        return best;
    }

    // [day, next row index] to show: yesterday while its last row is ahead, else today, else tomorrow once today is done.
    function pick(days as Array, nowSec as Number, todayIso as String, lat as Double, lon as Double) as Array? {
        var y = find(days, isoShift(todayIso, -1));
        var t = find(days, todayIso);
        if (y != null && showable(y[1] as Array, lat, lon)) {
            var yLast = lastAt(y[2] as Array<Array>);
            if (yLast != null && yLast > nowSec) { return [y, nextIndex(y[2] as Array<Array>, nowSec)] as Array; }
        }
        if (t == null || !showable(t[1] as Array, lat, lon)) { return null; }
        var tLast = lastAt(t[2] as Array<Array>);
        if (tLast != null && tLast > nowSec) { return [t, nextIndex(t[2] as Array<Array>, nowSec)] as Array; }
        var m = find(days, isoShift(todayIso, 1));
        if (m != null && showable(m[1] as Array, lat, lon)) { return [m, nextIndex(m[2] as Array<Array>, nowSec)] as Array; }
        return [t, null] as Array;
    }

    // One row above the next one (or the end when none is left), inside the list.
    function initialTop(nextIdx as Number?, count as Number) as Number {
        if (nextIdx == null) { return clampTop(count, count); }
        return clampTop(nextIdx - 1, count);
    }

    function clampTop(top as Number, count as Number) as Number {
        var max = count > 5 ? count - 5 : 0;
        return top < 0 ? 0 : (top > max ? max : top);
    }

    function load() as Array {
        var v = Storage.getValue(STORE_KEY);
        return v instanceof Array ? v as Array : [] as Array;
    }

    function save(days as Array) as Void {
        Storage.setValue(STORE_KEY, days);
    }

    function isNum(x) as Boolean {
        return x instanceof Number || x instanceof Float || x instanceof Double || x instanceof Long;
    }

    // [lat, lon] stored by SunTimes.location(), else null.
    function position() as Array<Double>? {
        var v = Storage.getValue(LOC_KEY);
        if (v instanceof Array && v.size() == 2 && isNum(v[0]) && isNum(v[1])) {
            return [v[0].toDouble(), v[1].toDouble()] as Array<Double>;
        }
        return null;
    }

    // The FamCal key from the private resource file; null when it is absent or empty.
    function apiKey() as String? {
        try {
            var v = Application.Properties.getValue("famcalKey");
            if (v instanceof String && !"".equals(v)) { return v as String; }
        } catch (e) {
            Parasha.log("famcal key unreadable");
        }
        return null;
    }

    // App open: when today or tomorrow is missing for this place, ask for a background run soon.
    function syncIfMissing() as Void {
        var pos = position();
        if (apiKey() == null || pos == null) { return; }
        if (!missingSoon(load(), placeFor(pos[0], pos[1]), todayIso())) { return; }
        Parasha.log("famcal soon");
        try {
            Parasha.registerSoon(Background.getTemporalEventRegisteredTime());
        } catch (e) {
            Parasha.log("famcal register failed " + e.getErrorMessage());
        }
    }
}
