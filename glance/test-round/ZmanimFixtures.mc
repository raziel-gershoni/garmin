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
}
