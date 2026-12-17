import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Timer;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Opened from the glance on the Venu: the Hebrew date along the top rim, the parasha along the
// bottom rim, the Gregorian date (weekday, day.month) under 12, and the day's zmanim in the middle
// (five rows, scrolled by DetailDelegate); without a stored day, sunrise and sunset.
class DetailView extends WatchUi.View {

    var top = 0;
    var count = 0;           // rows in the shown list; 0 on the fallback screen
    var shown as String? = null;   // date of the shown day; a new date re-centres on the next row
    private var _timer as Timer.Timer? = null;

    function initialize() {
        View.initialize();
    }

    function scroll(rows as Number) as Void {
        top = Zmanim.clampTop(top + rows, count);
        WatchUi.requestUpdate();
    }

    // Repaint on each minute boundary so the next-row highlight moves on time.
    function onShow() as Void {
        arm();
    }

    function onHide() as Void {
        if (_timer != null) {
            _timer.stop();
            _timer = null;
        }
    }

    private function arm() as Void {
        var t = new Timer.Timer();
        _timer = t;
        t.start(method(:onMinute), (60 - System.getClockTime().sec) * 1000, false);
    }

    function onMinute() as Void {
        WatchUi.requestUpdate();
        arm();
    }

    function onLayout(dc as Dc) as Void {
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var c = w / 2;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setAntiAlias(true);
        var day = Today.at(Time.now(), null);
        var t = day[0] as Gregorian.Info;
        var sun = day[2] as Array<Number>?;
        var hdate = HebrewCalendar.fromFixed(day[3] as Number);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        RoundText.drawRim(dc, c, c, w, RoundText.fitRim(dc, RoundText.dateOptions(hdate), w, false), true);
        var title = Parasha.titleFor(day[3] as Number);
        if (title != null) {
            dc.setColor(0xFFAA00, Graphics.COLOR_TRANSPARENT);
            RoundText.drawRim(dc, c, c, w, RoundText.fitRim(dc, RoundText.titleOptions(title), w, false), false);
        }

        var hebrew = RoundText.font(RoundText.REGULAR, 28, w);
        var digits = RoundText.font("RobotoCondensedBold", 30, w);
        RoundText.drawGregorian(dc, t, c, c, w, false);

        var pos = Zmanim.position();
        var picked = null;
        if (pos != null) {
            picked = Zmanim.pick(Zmanim.load(), Time.now().value(), Zmanim.todayIso(), pos[0], pos[1]);
        }
        if (picked == null) {
            count = 0;
            shown = null;
            var gap = 8 * w / 390;
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            RoundText.drawPair(dc, c, c - 40 * w / 390, WatchUi.loadResource(Rez.Strings.Sunrise) as String, hebrew,
                SunTimes.format(sun == null ? null : sun[0]), digits, gap);
            RoundText.drawPair(dc, c, c + 10 * w / 390, WatchUi.loadResource(Rez.Strings.Sunset) as String, hebrew,
                SunTimes.format(sun == null ? null : sun[1]), digits, gap);
            return;
        }
        drawRows(dc, w, picked as Array, digits);
    }

    private function drawRows(dc as Dc, w as Number, picked as Array, digits as Graphics.VectorFont) as Void {
        var day = picked[0] as Array;
        var rows = day[2] as Array<Array>;
        var next = picked[1] as Number?;
        count = rows.size();
        if (!(day[0] as String).equals(shown)) {
            top = Zmanim.initialTop(next, count);
            shown = day[0] as String;
        }
        var now = Time.now().value();
        for (var i = 0; i < 5 && top + i < count; i++) {
            var r = rows[top + i];
            var idx = r[0] as Number;
            var at = r[1] as Number?;
            var isNext = next != null && top + i == next;
            var past = at != null && at <= now;
            var color = Zmanim.isWindow(idx) ? (past ? 0x5A5A5A : 0xFFAA00)
                : (past ? 0x5A5A5A : (isNext ? Graphics.COLOR_WHITE : 0xBBBBBB));
            var y = (126 + 35 * i) * w / 390;
            var name = ZmanimNames.fit(dc, idx, isNext, w);
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.drawText(342 * w / 390, y, name[1] as Graphics.VectorFont, name[0] as String, Graphics.TEXT_JUSTIFY_RIGHT);
            dc.drawText(52 * w / 390, y, digits, SunTimes.format(r[2] as Number?), Graphics.TEXT_JUSTIFY_LEFT);
        }
    }
}
