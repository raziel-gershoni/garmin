import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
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
