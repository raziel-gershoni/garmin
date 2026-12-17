import Toybox.Application.Storage;
import Toybox.Lang;

// Lets a test use the real Storage keys (zmanim, position and the parasha cache) and put them back
// as they were, so a test run leaves the simulator's own data alone.
(:test)
module ZmanimTestStore {
    function keys() as Array<String> {
        return [Zmanim.STORE_KEY, Zmanim.LOC_KEY, Parasha.ITEMS_KEY, Parasha.FETCHED_AT_KEY, Parasha.END_RD_KEY, Parasha.RAN_AT_KEY] as Array<String>;
    }

    function save() as Array {
        var k = keys();
        var out = [] as Array;
        for (var i = 0; i < k.size(); i++) { out.add(Storage.getValue(k[i])); }
        return out;
    }

    function restore(saved as Array) as Void {
        var k = keys();
        for (var i = 0; i < k.size(); i++) {
            if (saved[i] == null) { Storage.deleteValue(k[i]); } else { Storage.setValue(k[i], saved[i]); }
        }
    }
}
