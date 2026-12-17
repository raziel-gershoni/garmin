import Toybox.Application;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.StringUtil;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;

// Weekly parasha (Israel schedule) and holidays, fetched from Hebcal by a background
// service and cached in Storage as [[rd, hebrewTitle, isParasha], ...].
(:glance, :background)
module Parasha {

    const ITEMS_KEY = "hc";
    const FETCHED_AT_KEY = "hcAt";
    const END_RD_KEY = "hcEnd";
    const SPAN_KEY = "hcSpan";
    const RAN_AT_KEY = "hcRan";   // when a background run last started (the platform's own record resets at app start)
    const DEFAULT_SPAN_DAYS = 42;
    const MIN_SPAN_DAYS = 14;
    const MAX_AGE_SEC = 72000; // 20 hours
    const TEMPORAL_PERIOD_SEC = 3600;
    const SOON_GRACE_SEC = 300;
    // What scheduleSync does (syncAction).
    const SYNC_NONE = 0;
    const SYNC_SOON = 1;
    const SYNC_KEEP = 2;
    const SYNC_HOURLY = 3;

    // Set by the app when a background sync finishes, so views reload the cache.
    var changed = false;

    // Parasha of the first Shabbat on or after hebrewRd; on a Shabbat without one, that day's holiday.
    function titleFor(hebrewRd as Number) as String? {
        var items = Storage.getValue(ITEMS_KEY);
        if (!(items instanceof Array)) {
            return null;
        }
        var shabbat = HebrewCalendar.shabbatOnOrAfter(hebrewRd);
        var holiday = null;
        for (var i = 0; i < items.size(); i++) {
            var item = items[i] as Array;
            if (item[0] != shabbat) {
                continue;
            }
            var title = item[1] as String;
            if (item[2]) {
                return title;
            }
            // Prefer the holiday itself over "ערב ..." (eve) entries.
            if (holiday == null || (holiday as String).find("ערב ") == 0) {
                holiday = title;
            }
        }
        return holiday;
    }

    function needsRefresh(todayRd as Number) as Boolean {
        var at = Storage.getValue(FETCHED_AT_KEY);
        var endRd = Storage.getValue(END_RD_KEY);
        if (!(at instanceof Number) || !(endRd instanceof Number) || !(Storage.getValue(ITEMS_KEY) instanceof Array)) {
            return true;
        }
        return Time.now().value() - at > MAX_AGE_SEC || endRd - todayRd < MIN_SPAN_DAYS;
    }

    // Called from the foreground. At app start (soon) with an empty cache, fetch as soon as allowed
    // (registerSoon). A one-off that has not run yet is kept (syncAction). Otherwise, including after
    // a failed background run, retry hourly, so an offline watch does not wake every 5 minutes.
    function scheduleSync(soon as Boolean) as Void {
        if (!(Toybox has :Background)) {
            return;
        }
        // Registering can be refused (e.g. from a glance on some firmware): fall back to hourly; the
        // next start tries again.
        try {
            var registered = Background.getTemporalEventRegisteredTime();
            var fired = firedSec();
            var now = Time.now().value();
            var action = syncAction(soon, Storage.getValue(ITEMS_KEY) != null, registered, fired, now);
            if (action == SYNC_SOON) {
                registerSoon(registered);
            } else if (action == SYNC_KEEP) {
                log("sync soon kept, due " + ((registered as Time.Moment).value() - now) + "s, last run "
                    + (fired == null ? "never" : (now - fired) + "s ago"));
            } else if (action == SYNC_HOURLY) {
                Background.registerForTemporalEvent(new Time.Duration(TEMPORAL_PERIOD_SEC));
                log("sync hourly");
            }
        } catch (e) {
            log("sync failed: " + e.getErrorMessage());
            try {
                Background.registerForTemporalEvent(new Time.Duration(TEMPORAL_PERIOD_SEC));
            } catch (e2) {
                log("hourly failed: " + e2.getErrorMessage());
            }
        }
    }

    // The decision behind scheduleSync. soon: an app or glance start (else: a background run just
    // ended); cached: the parasha cache exists; lastSec: when the last background run started, if
    // ever (firedSec).
    // A one-off still waiting to fire is kept either way, so neither the glance nor another run's end
    // cancels the app's fetch-soon; once it has fired, the hourly takes over again.
    function syncAction(soon as Boolean, cached as Boolean, registered as Time.Moment or Time.Duration or Null,
                        lastSec as Number?, nowSec as Number) as Number {
        if (soon && !cached) {
            return SYNC_SOON;
        }
        if (pendingSoon(registered, lastSec, nowSec)) {
            return SYNC_KEEP;
        }
        return registered instanceof Time.Duration ? SYNC_NONE : SYNC_HOURLY;
    }

    // A one-off that has not fired yet: set after the last event, and not more than SOON_GRACE_SEC
    // overdue (registerSoon never sets one in the past, so an older one is stale and gives way).
    function pendingSoon(registered as Time.Moment or Time.Duration or Null, lastSec as Number?, nowSec as Number) as Boolean {
        return registered instanceof Time.Moment && (lastSec == null || registered.value() > lastSec)
            && registered.value() > nowSec - SOON_GRACE_SEC;
    }

    function lastEventSec() as Number? {
        var last = Background.getLastTemporalEventTime();
        return last == null ? null : last.value();
    }

    // When the last background run started: the platform's record, which reads null after any app
    // or glance start, merged with the time each run stores itself (RAN_AT_KEY).
    function firedSec() as Number? {
        var ran = Storage.getValue(RAN_AT_KEY);
        return latest(lastEventSec(), ran instanceof Number ? ran as Number : null);
    }

    function latest(a as Number?, b as Number?) as Number? {
        if (a == null) {
            return b;
        }
        return (b != null && b > a) ? b : a;
    }

    // Registers the one-off sync for now, or 5 minutes after the last event if that is later (the
    // platform's spacing), unless one is already waiting. Callers wrap it in try/catch.
    function registerSoon(registered as Time.Moment or Time.Duration or Null) as Void {
        var lastSec = lastEventSec();
        var now = Time.now().value();
        if (pendingSoon(registered, firedSec(), now)) {
            return;
        }
        var at = (lastSec != null && lastSec + 300 > now) ? lastSec + 300 : now;
        Background.registerForTemporalEvent(new Time.Moment(at));
        log("sync soon, last " + (lastSec == null ? "none" : (now - lastSec) + "s ago"));
    }

    // A line in the app's log file (/GARMIN/APPS/LOGS/<APP>.TXT, if that file exists), with the time.
    function log(message as String) as Void {
        var c = System.getClockTime();
        System.println(c.hour.format("%02d") + ":" + c.min.format("%02d") + " " + message);
    }

    function todayRd() as Number {
        var t = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        return HebrewCalendar.fixedFromGregorian(t.year as Number, t.month as Number, t.day as Number);
    }

    // "2026-10-24" -> R.D.
    function rdFromIso(date as String) as Number {
        return HebrewCalendar.fixedFromGregorian(
            date.substring(0, 4).toNumber(), date.substring(5, 7).toNumber(), date.substring(8, 10).toNumber());
    }

    function isoFromInfo(t as Gregorian.Info) as String {
        return (t.year as Number).format("%04d") + "-" + (t.month as Number).format("%02d") + "-" + (t.day as Number).format("%02d");
    }

    // Drops parentheses (bidi would mirror them) and a trailing Gregorian-style year ("ראש השנה 5787").
    function cleanTitle(title as String) as String {
        var chars = title.toCharArray();
        var out = [] as Array<Char>;
        for (var i = 0; i < chars.size(); i++) {
            if (chars[i] != '(' && chars[i] != ')') {
                out.add(chars[i]);
            }
        }
        var end = out.size();
        while (end > 0 && ((out[end - 1] >= '0' && out[end - 1] <= '9') || out[end - 1] == ' ')) {
            end--;
        }
        return StringUtil.charArrayToString(out.slice(0, end));
    }

    // Turns a Hebcal JSON response into cache items. Keeps parashot and holidays only.
    function compact(data as Dictionary) as Array<Array> {
        var out = [] as Array<Array>;
        var items = data["items"];
        if (!(items instanceof Array)) {
            return out;
        }
        for (var i = 0; i < items.size(); i++) {
            var item = items[i];
            if (!(item instanceof Dictionary)) {
                continue;
            }
            var category = item["category"];
            var date = item["date"];
            var hebrew = item["hebrew"];
            if (!(date instanceof String) || !(hebrew instanceof String) || date.length() < 10) {
                continue;
            }
            var isParasha = "parashat".equals(category);
            if (isParasha || "holiday".equals(category)) {
                out.add([rdFromIso(date), cleanTitle(hebrew), isParasha]);
            }
        }
        return out;
    }
}

(:background)
class ParashaService extends System.ServiceDelegate {

    function initialize() {
        ServiceDelegate.initialize();
    }

    // The one place the service ends; subclasses override it to chain more work first.
    function finish(result as Boolean?) as Void {
        Background.exit(result);
    }

    function onTemporalEvent() as Void {
        Storage.setValue(Parasha.RAN_AT_KEY, Time.now().value());
        if (!Parasha.needsRefresh(Parasha.todayRd())) {
            Parasha.log("event: cache fresh");
            finish(null);
            return;
        }
        Parasha.log("event: fetching, phone " + System.getDeviceSettings().phoneConnected);
        var span = Storage.getValue(Parasha.SPAN_KEY);
        if (!(span instanceof Number)) {
            span = Parasha.DEFAULT_SPAN_DAYS;
        }
        var now = Time.now();
        var params = {
            "v" => "1", "cfg" => "json", "i" => "on", "s" => "on", "maj" => "on",
            "min" => "off", "mod" => "off", "nx" => "off", "mf" => "off", "ss" => "off", "leyning" => "off",
            "start" => Parasha.isoFromInfo(Gregorian.info(now, Time.FORMAT_SHORT)),
            "end" => Parasha.isoFromInfo(Gregorian.info(now.add(new Time.Duration(span * 86400)), Time.FORMAT_SHORT))
        };
        Communications.makeWebRequest("https://www.hebcal.com/hebcal", params,
            {:method => Communications.HTTP_REQUEST_METHOD_GET,
             :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON},
            method(:onResponse));
    }

    function onResponse(code as Number, data as Dictionary or String or Null) as Void {
        var span = Storage.getValue(Parasha.SPAN_KEY);
        if (!(span instanceof Number)) {
            span = Parasha.DEFAULT_SPAN_DAYS;
        }
        var stats = System.getSystemStats();
        Parasha.log("hebcal " + code + " mem " + stats.usedMemory + "/" + stats.totalMemory);
        if (code == 200 && data instanceof Dictionary) {
            var items = Parasha.compact(data);
            Parasha.log("hebcal items " + items.size());
            Storage.setValue(Parasha.ITEMS_KEY, items);
            Storage.setValue(Parasha.FETCHED_AT_KEY, Time.now().value());
            Storage.setValue(Parasha.END_RD_KEY, Parasha.todayRd() + span);
            finish(true);
            return;
        }
        if (code == Communications.NETWORK_RESPONSE_OUT_OF_MEMORY && span > Parasha.MIN_SPAN_DAYS) {
            Storage.setValue(Parasha.SPAN_KEY, span / 2);
        }
        finish(false);
    }
}
