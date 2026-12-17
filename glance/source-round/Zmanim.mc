import Toybox.Application;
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
}
