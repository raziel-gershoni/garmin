import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Test;

(:test)
function zmNamesFitRows(logger as Logger) as Boolean {
    var w = System.getDeviceSettings().screenWidth;
    var dc = GlanceTestSupport.dc(w, System.getDeviceSettings().screenHeight);
    var ok = true;
    for (var i = 0; i < Zmanim.KEYS.size(); i++) {
        for (var b = 0; b < 2; b++) {
            var f = ZmanimNames.fit(dc, i, b == 1, w);
            if (dc.getTextWidthInPixels(f[0] as String, f[1] as Graphics.VectorFont) > ZmanimNames.NAME_MAX * w / 390) {
                logger.error(Zmanim.KEYS[i] + (b == 1 ? " bold" : "") + " does not fit");
                ok = false;
            }
        }
    }
    return ok && "שקיעה".equals(ZmanimNames.full(14)) && ZmanimNames.short(14) == null
        && "צה״כ לחומרא".equals(ZmanimNames.short(16));
}

(:test)
function zmDetailScrollsToEnd(logger as Logger) as Boolean {
    var saved = ZmanimTestStore.save();
    try {
        var w = System.getDeviceSettings().screenWidth;
        var dc = GlanceTestSupport.dc(w, System.getDeviceSettings().screenHeight);
        var now = Time.now().value();
        var ats = [] as Array;
        for (var i = 0; i < 16; i++) { ats.add(now - 3 * 3600 + 60 + i * 1800); }   // rows 0-5 past, row 6 next
        SunTimes.location();   // uses up its 15-minute read now, so onUpdate cannot overwrite "loc" below
        Application.Storage.setValue(Zmanim.LOC_KEY, [32.4618d, 35.0455d]);
        Zmanim.save([[Zmanim.todayIso(), ["harish", 32.4618d, 35.0455d], ZmanimFixtures.rows(ats)]]);
        var view = new DetailView();
        view.onLayout(dc);
        view.onUpdate(dc);
        var opened = view.count == 16 && view.top == 5;
        view.scroll(4); view.scroll(4); view.scroll(4);
        view.onUpdate(dc);
        var end = view.top == 11;
        view.scroll(-40);
        var start = view.top == 0;
        Zmanim.save([]);
        view.onUpdate(dc);
        var fallback = view.count == 0;
        return opened && end && start && fallback;
    } finally {
        ZmanimTestStore.restore(saved);
    }
}
