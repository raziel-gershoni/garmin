import Toybox.Application.Storage;
import Toybox.Lang;

// Lets a test use the real Storage keys and put them back as they were.
(:test)
module ZmanimTestStore {
    function save() as Array {
        return [Storage.getValue(Zmanim.STORE_KEY), Storage.getValue(Zmanim.LOC_KEY)] as Array;
    }

    function restore(saved as Array) as Void {
        var keys = [Zmanim.STORE_KEY, Zmanim.LOC_KEY];
        for (var i = 0; i < 2; i++) {
            if (saved[i] == null) { Storage.deleteValue(keys[i]); } else { Storage.setValue(keys[i], saved[i]); }
        }
    }
}
