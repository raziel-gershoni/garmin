import Toybox.Application;
import Toybox.Lang;
import Toybox.Test;
import Toybox.Time;

(:test)
class FakeZmanimService extends ZmanimService {
    var requests = [] as Array<Dictionary>;
    var headers = null as Dictionary?;
    var exits = 0;
    var exitValue = null as Boolean?;
    var fakeKey = "test-key" as String?;
    function initialize() { ZmanimService.initialize(); }
    function key() as String? { return fakeKey; }
    function request(params as Dictionary, h as Dictionary) as Void { requests.add(params); headers = h; }
    function exitWith(result as Boolean?) as Void { exits++; exitValue = result; }
}

(:test)
module ZmanimServiceSetup {
    // Harish position, empty zmanim store.
    function harish() as Void {
        Application.Storage.setValue(Zmanim.LOC_KEY, [32.4618d, 35.0455d]);
        Application.Storage.deleteValue(Zmanim.STORE_KEY);
    }
    function answer(iso as String) as Dictionary {
        return ZmanimFixtures.answer(iso, [ZmanimFixtures.row("CHATZOT", iso + "T11:35:00+02:00", "11:35")]);
    }
}

(:test)
function zmServiceFetchesThreeByTown(logger as Logger) as Boolean {
    var saved = ZmanimTestStore.save();
    ZmanimServiceSetup.harish();
    var today = Zmanim.todayIso();
    var s = new FakeZmanimService();
    s.finish(null);
    var first = s.requests.size() == 1 && "harish".equals(s.requests[0]["city"]) && today.equals(s.requests[0]["date"])
        && "Bearer test-key".equals(s.headers["Authorization"]);
    s.onDay(200, ZmanimServiceSetup.answer(today));
    s.onDay(200, ZmanimServiceSetup.answer(Zmanim.isoShift(today, 1)));
    s.onDay(200, ZmanimServiceSetup.answer(Zmanim.isoShift(today, 2)));
    var ok = first && s.requests.size() == 3 && Zmanim.isoShift(today, 1).equals(s.requests[1]["date"])
        && s.exits == 1 && s.exitValue == true && Zmanim.load().size() == 3;
    ZmanimTestStore.restore(saved);
    return ok;
}

(:test)
function zmServiceStopsOnError(logger as Logger) as Boolean {
    var saved = ZmanimTestStore.save();
    ZmanimServiceSetup.harish();
    var s = new FakeZmanimService();
    s.finish(null);
    s.onDay(401, {"error" => {"code" => "INVALID_KEY", "message" => "x"}});
    var ok = s.requests.size() == 1 && s.exits == 1 && s.exitValue == null && Zmanim.load().size() == 0;
    ZmanimTestStore.restore(saved);
    return ok;
}

(:test)
function zmServiceStopsOnBleError(logger as Logger) as Boolean {
    var saved = ZmanimTestStore.save();
    ZmanimServiceSetup.harish();
    var s = new FakeZmanimService();
    s.finish(true);
    s.onDay(200, ZmanimServiceSetup.answer(Zmanim.todayIso()));
    s.onDay(-104, null);
    var ok = s.requests.size() == 2 && s.exits == 1 && s.exitValue == true && Zmanim.load().size() == 1;
    ZmanimTestStore.restore(saved);
    return ok;
}

(:test)
function zmServiceDateMismatch(logger as Logger) as Boolean {
    var saved = ZmanimTestStore.save();
    ZmanimServiceSetup.harish();
    var s = new FakeZmanimService();
    s.finish(null);
    s.onDay(200, ZmanimServiceSetup.answer("2001-01-01"));
    var ok = s.exits == 1 && Zmanim.load().size() == 0;
    ZmanimTestStore.restore(saved);
    return ok;
}

(:test)
function zmServiceNoKeyNoPositionUpToDate(logger as Logger) as Boolean {
    var saved = ZmanimTestStore.save();
    ZmanimServiceSetup.harish();
    var noKey = new FakeZmanimService();
    noKey.fakeKey = null;
    noKey.finish(false);
    Application.Storage.deleteValue(Zmanim.LOC_KEY);
    var noPos = new FakeZmanimService();
    noPos.finish(null);
    ZmanimServiceSetup.harish();
    var today = Zmanim.todayIso();
    var h = Zmanim.placeFor(32.4618d, 35.0455d);
    var full = [] as Array;
    for (var k = 0; k <= 6; k++) { full.add([Zmanim.isoShift(today, k), h, ZmanimFixtures.rows([Time.now().value() + 3600])]); }
    Zmanim.save(full);
    var fresh = new FakeZmanimService();
    fresh.finish(true);
    var ok = noKey.requests.size() == 0 && noKey.exits == 1 && noKey.exitValue == false
        && noPos.requests.size() == 0 && noPos.exits == 1
        && fresh.requests.size() == 0 && fresh.exits == 1 && fresh.exitValue == true;
    ZmanimTestStore.restore(saved);
    return ok;
}
