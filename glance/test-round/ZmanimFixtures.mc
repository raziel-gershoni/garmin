import Toybox.Lang;

// Builders for FamCal /day answers, shaped like the real JSON.
(:test)
module ZmanimFixtures {
    function row(key as String, at as String?, local as String?) as Dictionary {
        return {"key" => key, "at" => at, "local" => local, "opinion" => null, "name" => "x"};
    }

    function answer(date as String, rows as Array) as Dictionary {
        return {"date" => date, "rows" => rows};
    }

    // Stored rows [[i, ats[i], 0], ...]: key index i, local secs unused.
    function rows(ats as Array) as Array<Array> {
        var out = [] as Array<Array>;
        for (var i = 0; i < ats.size(); i++) { out.add([i, ats[i], 0] as Array); }
        return out;
    }
}
