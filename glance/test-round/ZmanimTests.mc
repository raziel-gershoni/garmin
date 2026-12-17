import Toybox.Lang;
import Toybox.Test;

(:test)
function zmIsoToUnix(logger as Logger) as Boolean {
    return Zmanim.isoToUnix("2026-12-16T11:35:00+02:00") == 1797413700
        && Zmanim.isoToUnix("2026-12-18T16:19:00+02:00") == 1797603540
        && Zmanim.isoToUnix("2027-06-19T00:41:00+03:00") == 1813354860
        && Zmanim.isoToUnix("2026-12-16T09:35:00Z") == 1797413700
        && Zmanim.isoToUnix("garbage") == null && Zmanim.isoToUnix(null) == null
        && Zmanim.hhmmToSecs("11:35") == 41700 && Zmanim.hhmmToSecs("00:41") == 2460
        && Zmanim.hhmmToSecs("") == null && Zmanim.hhmmToSecs(null) == null;
}

(:test)
function zmCompactWeekday(logger as Logger) as Boolean {
    var out = Zmanim.compact(ZmanimFixtures.answer("2026-12-16", [
        ZmanimFixtures.row("SOF_TFILA", "2026-12-16T09:54:00+02:00", "09:54"),
        ZmanimFixtures.row("CHATZOT", "2026-12-16T11:35:00+02:00", "11:35"),
        ZmanimFixtures.row("SOMETHING_NEW", "2026-12-16T12:00:00+02:00", "12:00"),
        ZmanimFixtures.row("CHATZOT_HALAYLA", "2026-12-16T23:35:00+02:00", "23:35")]));
    return out != null && out.size() == 3
        && out[0][0] == 5 && out[0][1] == 1797407640 && out[0][2] == 35640
        && out[1][0] == 6 && out[1][1] == 1797413700 && out[1][2] == 41700
        && out[2][0] == 20 && out[2][1] == 1797456900 && out[2][2] == 84900;
}

(:test)
function zmCompactEveRestAndSummer(logger as Logger) as Boolean {
    var fri = Zmanim.compact(ZmanimFixtures.answer("2026-12-18", [
        ZmanimFixtures.row("CANDLE_LIGHTING", "2026-12-18T16:19:00+02:00", "16:19"),
        ZmanimFixtures.row("SHKIA", "2026-12-18T16:59:00+02:00", "16:59")]));
    var sat = Zmanim.compact(ZmanimFixtures.answer("2026-12-19", [
        ZmanimFixtures.row("SHABBAT_ENDS", "2026-12-19T17:22:00+02:00", "17:22")]));
    var summer = Zmanim.compact(ZmanimFixtures.answer("2027-06-18", [
        ZmanimFixtures.row("CHATZOT_HALAYLA", "2027-06-19T00:41:00+03:00", "00:41")]));
    return fri[0][0] == 12 && fri[0][1] == 1797603540 && fri[0][2] == 58740 && Zmanim.isWindow(12)
        && fri[1][0] == 14 && fri[1][1] == 1797605940 && !Zmanim.isWindow(14)
        && sat[0][0] == 17 && sat[0][1] == 1797693720 && Zmanim.isWindow(17)
        && summer[0][0] == 20 && summer[0][1] == 1813354860 && summer[0][2] == 2460;
}

(:test)
function zmCompactNullsAndErrors(logger as Logger) as Boolean {
    var nulls = Zmanim.compact(ZmanimFixtures.answer("2026-12-16", [ZmanimFixtures.row("NETZ", null, null)]));
    var err = {"error" => {"code" => "INVALID_KEY", "message" => "x"}};
    return nulls[0][0] == 2 && nulls[0][1] == null && nulls[0][2] == null
        && Zmanim.compact(err) == null
        && Zmanim.compact(ZmanimFixtures.answer("2026-12-16", [ZmanimFixtures.row("NOPE", null, null)])) == null
        && "INVALID_KEY".equals(Zmanim.errorCode(err))
        && Zmanim.errorCode(null) == null && Zmanim.errorCode("text") == null;
}
