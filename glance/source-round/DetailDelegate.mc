import Toybox.Lang;
import Toybox.WatchUi;

// Swipes scroll the zmanim list by four rows (one row stays for context). Back is left alone,
// so swiping right still closes the app.
class DetailDelegate extends WatchUi.BehaviorDelegate {
    private var _view as DetailView;

    function initialize(view as DetailView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onNextPage() as Boolean {
        _view.scroll(4);
        return true;
    }

    function onPreviousPage() as Boolean {
        _view.scroll(-4);
        return true;
    }
}
