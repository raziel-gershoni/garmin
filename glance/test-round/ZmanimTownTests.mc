import Toybox.Lang;
import Toybox.Test;

(:test)
function zmTownsMatchFamcal(logger as Logger) as Boolean {
    var n = ZmanimTowns.SLUGS.size();
    var h = -1;
    for (var i = 0; i < n; i++) { if ("harish".equals(ZmanimTowns.SLUGS[i])) { h = i; } }
    return n >= 51 && ZmanimTowns.LATS.size() == n && ZmanimTowns.LONS.size() == n
        && "jerusalem".equals(ZmanimTowns.SLUGS[0]) && h >= 0
        && (ZmanimTowns.LATS[h] - 32.4618).abs() < 0.00005
        && (ZmanimTowns.LONS[h] - 35.0455).abs() < 0.00005;
}
