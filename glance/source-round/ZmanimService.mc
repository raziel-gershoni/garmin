import Toybox.Application;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

// The parasha step runs as ever; then up to PER_RUN missing days come from FamCal, one after another.
// Garmin ends a background job 30 s after it starts, so no request starts after Zmanim.BUDGET_MS,
// leaving 10 s for the last answer; the rest waits for the next run. An answer slower than that is
// still cut off at 30 s (days already stored stay).
(:background)
class ZmanimService extends ParashaService {
    private var _start as Number;
    private var _result as Boolean? = null;
    private var _stored as Boolean = false;
    private var _exited as Boolean = false;
    private var _queue as Array<String> = [] as Array<String>;
    private var _next as Number = 0;
    private var _place as Array? = null;
    private var _asked as String = "";

    function initialize() {
        ParashaService.initialize();
        _start = System.getTimer();   // the service is made when the background job starts
    }

    function elapsedMs() as Number {
        return System.getTimer() - _start;
    }

    function finish(result as Boolean?) as Void {
        _result = result;
        run();
    }

    function run() as Void {
        if (key() == null) {
            Parasha.log("famcal no key");
            exitWith(_result);
            return;
        }
        var pos = Zmanim.position();
        if (pos == null) {
            Parasha.log("famcal no position");
            exitWith(_result);
            return;
        }
        var today = Zmanim.todayIso();
        var days = Zmanim.prune(Zmanim.load(), today, Time.now().value());
        Zmanim.save(days);
        var place = Zmanim.placeFor(pos[0], pos[1]);
        _place = place;
        _queue = Zmanim.toFetch(days, place, today);
        if (_queue.size() == 0) {
            Parasha.log("famcal up to date");
            exitWith(_result);
            return;
        }
        askNext();
    }

    function key() as String? {
        return Zmanim.apiKey();
    }

    function request(params as Dictionary, headers as Dictionary) as Void {
        Communications.makeWebRequest(Zmanim.BASE_URL + "day", params,
            {:method => Communications.HTTP_REQUEST_METHOD_GET, :headers => headers,
             :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON},
            method(:onDay));
    }

    function exitWith(result as Boolean?) as Void {
        Background.exit(result);
    }

    // Exactly one exit per run: true when a day was stored, else the parasha's result.
    private function done() as Void {
        if (_exited) { return; }
        _exited = true;
        exitWith(_stored ? true : _result);
    }

    private function askNext() as Void {
        if (_next >= _queue.size()) {
            done();
            return;
        }
        if (elapsedMs() > Zmanim.BUDGET_MS) {
            Parasha.log("famcal out of time, " + (_queue.size() - _next) + " left");
            done();
            return;
        }
        var place = _place as Array;
        _asked = _queue[_next];
        _next++;
        Parasha.log("famcal ask " + _asked + " " + (place[0] != null ? place[0] : "point"));
        request(Zmanim.params(place, _asked), {"Authorization" => "Bearer " + key()});
    }

    function onDay(code as Number, data as Dictionary or String or Null) as Void {
        var stats = System.getSystemStats();
        var err = Zmanim.errorCode(data);
        Parasha.log("famcal " + code + (err != null ? " " + err : "") + " mem " + stats.usedMemory + "/" + stats.totalMemory);
        if (code != 200 || !(data instanceof Dictionary)) {
            done();
            return;
        }
        if (!_asked.equals(data["date"])) {
            Parasha.log("famcal date mismatch");
            done();
            return;
        }
        var rows = Zmanim.compact(data);
        if (rows == null) {
            Parasha.log("famcal bad answer");
            done();
            return;
        }
        Zmanim.save(Zmanim.put(Zmanim.load(), [_asked, _place, rows] as Array));
        _stored = true;
        Parasha.log("famcal stored " + _asked + " rows " + rows.size());
        askNext();
    }
}
