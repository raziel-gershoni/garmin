import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Per-watch choices for the app: the background service and the first view.
(:background)
module Hooks {

    function service() as System.ServiceDelegate {
        return new ZmanimService();
    }

    function initialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        SunTimes.location();
        Zmanim.syncIfMissing();
        var view = new DetailView();
        return [view, new DetailDelegate(view)];
    }
}
