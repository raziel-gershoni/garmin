# Venu Zmanim Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The Venu's Hebrew Date app shows the day's zmanim from FamCal's API (Sephardi set, by town in FamCal's Israeli towns, else by point), fetched in the background through the phone and kept for a week.

**Architecture:** The shared `ParashaService` gets a `finish()` hook; on the Venu a subclass `ZmanimService` runs the parasha step unchanged, then up to 3 `/day` requests in a chain, storing each day in Storage `zm`. Pure logic (parsing, places, day choice) lives in a `Zmanim` module with unit tests; the screen (`DetailView`, Venu) draws 5 rows of the chosen day and scrolls with a `BehaviorDelegate`. Per-watch `Hooks` modules pick the service and the initial view, so the Instinct and the face keep today's behaviour.

**Tech Stack:** Monkey C, Connect IQ SDK 9.2.0 (`monkeyc`, `monkeydo`), Node for the town-list generator.

**Spec:** `docs/superpowers/specs/2026-12-16-venu-zmanim-design.md`

## Global Constraints

- Devices: `venu441mm` gets every new behaviour; `instinct3solar45mm` and the face (`face/`) behave exactly as today. `minApiLevel` stays 4.2.0.
- FamCal (`~/development/famcalbot`) is read-only: read files only; never edit, build, install, or call its live site from tests.
- Tests never touch the network and never contain the real key; a test key is the literal `"test-key"`.
- The key never appears in a log line, test, commit or the README. Never log request headers or options.
- Base URL constant: `https://zehayom.app/api/v1/` (was `famcal.bot` until the rebrand); endpoint `day`. Query parameters exactly: `city` (town) or `lat`+`lon` (4 decimals), plus `date` (`yyyy-MM-dd`) and `community=sephardi`. No `lang`, nothing else (FamCal answers 400 `UNKNOWN_PARAMETER` to anything extra).
- Header: `Authorization: Bearer <key>`; response type JSON.
- Storage: zmanim under key `zm`; position read from key `loc` (`[lat, lon]` Doubles, written by `SunTimes.location()`). Every Storage value stays under 8 KB.
- Logging through `Parasha.log`, every zmanim line starting `famcal `; response lines read `famcal <status> [<error code>] mem <used>/<total>`.
- Radii: town choice 3 km from a town's point (nearest wins); a point day matches within 2 km; a stored day is shown within 10 km.
- Days kept: yesterday (until its last row has passed) through today + 6. At most 3 day requests per background run, strictly one after another.
- Screen at 390 px, everything scaled by `w / 390`: 5 rows, row tops at y = 126 + 35·i; name right-aligned at x = 342, time left-aligned at x = 52; name in Noto Sans Hebrew Regular (Bold for the next row), sizes 28 → 26 → 24 for the full name, then the shorter form at 28 → 26 → 24, max name width 209; time in `RobotoCondensedBold` 30.
- Colours: past `0x5A5A5A`; later `0xBBBBBB`; next white with bold name; window rows (CANDLE_LIGHTING, CANDLE_LIGHTING_NOT_BEFORE, SHABBAT_ENDS, YOM_TOV_ENDS, SHABBAT_YOM_TOV_ENDS) `0xFFAA00` when next or later, `0x5A5A5A` when past.
- Hebrew text lives in string resources, never inline in code.
- Build/test (simulator running: `connectiq &`), from `glance/` or `face/`:
  `monkeyc -d $DEVICE -f monkey.jungle -o bin/test-$DEVICE.prg -y ~/.connectiq/developer_key.der -t && monkeydo bin/test-$DEVICE.prg $DEVICE -t`
  Release: `monkeyc -d $DEVICE -f monkey.jungle -o bin/X.prg -y ~/.connectiq/developer_key.der -r`.
- Every commit ends with:
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` and `Claude-Session: https://claude.ai/code/session_01PH3Xcskp5dQWmBEt2yyvgD`.

## Review Focus

1. **Phone out of reach mid-chain** (Bluetooth error such as -104 after day 1 was stored): day 1 stays stored, no further request, `Background.exit` called exactly once. Pinned by `zmServiceStopsOnBleError` (Task 6).
2. **Fresh clone with no `resources-private/`**: both devices still build; on the Venu the job logs `famcal no key`, sends nothing, exits once; the screen shows sunrise/sunset. Pinned by `zmServiceNoKey` (Task 6) and the no-key build in Task 9.
3. **Midnight row both sides of midnight** (winter 23:4x, summer 00:4x): the screen keeps yesterday's list until its last row passes, and turns to tomorrow's after today's last row. Pinned by `zmPickAcrossMidnight` (Task 5).
4. **The glance re-registering the hourly event while the app's one-off is pending**: the one-off survives for 5 minutes. Pinned by `parashaPendingSoon` (Task 1).
5. **Swipes past either end and lists shorter than 5 rows**: the view clamps, never draws an empty row at the top. Pinned by `zmTopClamps` (Task 5) and `zmDetailScrollsToEnd` (Task 8).

---

### Task 1: Shared hooks and the one-off guard

**Files:**
- Modify: `common/source/Parasha.mc` (scheduleSync, new `pendingSoon`, `registerSoon`; ParashaService `finish`)
- Create: `glance/source-instinct/Hooks.mc`, `glance/source-round/Hooks.mc`
- Modify: `glance/source/HebrewDateApp.mc` (`getInitialView`, `getServiceDelegate`)
- Test: `common/test/CommonTests.mc`

**Interfaces:**
- Produces:
  - `Parasha.SOON_GRACE_SEC = 300`
  - `Parasha.pendingSoon(registered as Time.Moment or Time.Duration or Null, nowSec as Number) as Boolean`: true when `registered` is a Moment whose `value() > nowSec - SOON_GRACE_SEC`.
  - `Parasha.registerSoon(registered as Time.Moment or Time.Duration or Null) as Void`: the current "soon" body, moved here unchanged: does nothing when `registered` is a Moment; otherwise registers `last == null ? Time.now() : last.add(new Time.Duration(300))` and logs `sync soon, last …` as today. No try/catch inside; callers wrap it.
  - `ParashaService.finish(result as Boolean?) as Void`: calls `Background.exit(result)`. The three `Background.exit(...)` calls in `ParashaService` become `finish(...)` with the same values.
  - `Hooks.service() as System.ServiceDelegate` and `Hooks.initialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates]`, module annotated `(:background)`, one file per watch. In this task both files return `new ParashaService()` and `[new DetailView()]`.

- [ ] **Step 1: Write the failing test** in `common/test/CommonTests.mc` (add `import Toybox.Time;`):

```monkeyc
(:test)
function parashaPendingSoon(logger as Logger) as Boolean {
    return !Parasha.pendingSoon(null, 1000)
        && !Parasha.pendingSoon(new Time.Duration(3600), 1000)
        && Parasha.pendingSoon(new Time.Moment(1000 - 299), 1000)
        && !Parasha.pendingSoon(new Time.Moment(1000 - 301), 1000)
        && Parasha.pendingSoon(new Time.Moment(1300), 1000);
}
```

- [ ] **Step 2: Run on venu441mm (glance/) and see it fail to compile** (`pendingSoon` undefined).

- [ ] **Step 3: Implement.** `scheduleSync(soon)` becomes, inside the existing try:
  - `soon && Storage.getValue(ITEMS_KEY) == null` → `registerSoon(registered)`;
  - else `soon && pendingSoon(registered, Time.now().value())` → `log("sync soon kept")`, nothing registered;
  - else, as today: not a Duration → hourly.
  The `soon == false` path (from `onBackgroundData`) is unchanged. Add `finish()` and the Hooks files; `HebrewDateApp.getInitialView` keeps `Parasha.scheduleSync(true)` first, then `return Hooks.initialView();`; `getServiceDelegate` returns `[Hooks.service()]`.

- [ ] **Step 4: Run the suites**: glance/ on venu441mm and instinct3solar45mm, face/ on both. Expected: all PASS, `parashaPendingSoon` included.

- [ ] **Step 5: Commit** `git add common glance && git commit` — message: "Parasha: a pending one-off sync survives the glance; per-watch app hooks".

---

### Task 2: FamCal's town list, generated

**Files:**
- Create: `tools/famcal-towns.mjs`, `glance/source-round/ZmanimTowns.mc` (generated), `glance/test-round/ZmanimTownTests.mc`
- Modify: `glance/monkey.jungle` (`round.sourcePath` gains `;test-round`), `README.md` (one line in the tools list)

**Interfaces:**
- Produces: `(:background) module ZmanimTowns { const SLUGS as Array<String>; const LATS as Array<Float>; const LONS as Array<Float>; }`, parallel arrays in FamCal's order, Israeli rows only.

- [ ] **Step 1: Write the failing test** `glance/test-round/ZmanimTownTests.mc`:

```monkeyc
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
```

- [ ] **Step 2: Run on venu441mm; expect a compile failure** (`ZmanimTowns` undefined).

- [ ] **Step 3: Write `tools/famcal-towns.mjs`** (run as `cd tools && node famcal-towns.mjs`): reads `../../famcalbot/src/site/cities.ts` (path overridable by `argv[2]`), read-only. Every line whose trimmed text starts with `{ slug:` must match
  `/\{ slug: '([a-z0-9-]+)', geonameId: \d+, country: '([A-Z]{2})', latitude: (-?\d+\.\d+), longitude: (-?\d+\.\d+),/`, or the script throws naming the line. Keep `country === 'IL'`; throw if none. Write `glance/source-round/ZmanimTowns.mc` with a header comment (`// Generated by tools/famcal-towns.mjs from FamCal's src/site/cities.ts; do not edit.`), the coordinates copied verbatim as Float literals, then print `N Israeli towns`. Run it; expected output `51 Israeli towns`.

- [ ] **Step 4: Run on venu441mm and instinct3solar45mm.** Expected: PASS on Venu; Instinct unaffected (the test folder is Venu-only).

- [ ] **Step 5: Commit** tools script, generated file, test, jungle, README line ("`node famcal-towns.mjs` regenerates the Venu's town list from FamCal's `src/site/cities.ts` (read-only), when FamCal adds towns.").

---

### Task 3: Zmanim parsing

**Files:**
- Create: `glance/source-round/Zmanim.mc`, `glance/test-round/ZmanimTests.mc`, `glance/test-round/ZmanimFixtures.mc`

**Interfaces:**
- Produces (module `(:background) Zmanim`):
  - `const KEYS = ["ALOT","MISHEYAKIR","NETZ","SOF_SHMA_MGA","SOF_SHMA_GRA","SOF_TFILA","CHATZOT","MINCHA_GEDOLA","MINCHA_KETANA","PLAG_HALACHA_BERURA","PLAG_YALKUT_YOSEF","PLAG_GRA","CANDLE_LIGHTING","CANDLE_LIGHTING_NOT_BEFORE","SHKIA","TZEIT","TZEIT_LECHUMRA","SHABBAT_ENDS","YOM_TOV_ENDS","SHABBAT_YOM_TOV_ENDS","CHATZOT_HALAYLA"]`: a row's key index is its position here.
  - `function isWindow(idx as Number) as Boolean`: true for indices 12, 13, 17, 18, 19.
  - `function isoToUnix(s) as Number?`: `yyyy-MM-ddTHH:mm:ss±HH:MM` or `…Z` → Unix seconds (`Gregorian.moment` reads its fields as UTC; subtract the offset). Anything else, including null → null.
  - `function hhmmToSecs(s) as Number?`: `"HH:MM"` → seconds since midnight; else null.
  - `function compact(data as Dictionary) as Array<Array>?`: `data["rows"]` → `[[idx, atUnix?, localSecs?], …]` in FamCal's order. An unknown key is skipped and logged `famcal unknown key <KEY>`. Null when `rows` is missing or no known row remains.
  - `function errorCode(data) as String?`: `data["error"]["code"]` when present.
- `ZmanimFixtures` (`(:test)` module): `row(key as String, at as String?, local as String?) as Dictionary` (also sets `"opinion" => null, "name" => "x"`), `answer(date as String, rows as Array) as Dictionary` (`{"date" => date, "rows" => rows}`).

- [ ] **Step 1: Write the failing tests**:

```monkeyc
(:test)
function zmIsoToUnix(logger as Logger) as Boolean {
    return Zmanim.isoToUnix("2026-12-16T11:35:00+02:00") == 1797413700
        && Zmanim.isoToUnix("2026-12-18T16:19:00+02:00") == 1797603540
        && Zmanim.isoToUnix("2027-06-19T00:41:00+03:00") == 1813354860
        && Zmanim.isoToUnix("2026-12-16T09:35:00Z") == 1797413700
        && Zmanim.isoToUnix("garbage") == null && Zmanim.isoToUnix(null) == null
        && Zmanim.hhmmToSecs("11:35") == 41700 && Zmanim.hhmmToSecs("00:41") == 2460
        && Zmanim.hhmmToSecs("") == null && Zmanim.hhmmToSecs(null) == null;
}

(:test)
function zmCompactWeekday(logger as Logger) as Boolean {
    var out = Zmanim.compact(ZmanimFixtures.answer("2026-12-16", [
        ZmanimFixtures.row("SOF_TFILA", "2026-12-16T09:54:00+02:00", "09:54"),
        ZmanimFixtures.row("CHATZOT", "2026-12-16T11:35:00+02:00", "11:35"),
        ZmanimFixtures.row("SOMETHING_NEW", "2026-12-16T12:00:00+02:00", "12:00"),
        ZmanimFixtures.row("CHATZOT_HALAYLA", "2026-12-16T23:35:00+02:00", "23:35")]));
    return out != null && out.size() == 3
        && out[0][0] == 5 && out[0][1] == 1797407640 && out[0][2] == 35640
        && out[1][0] == 6 && out[1][1] == 1797413700 && out[1][2] == 41700
        && out[2][0] == 20 && out[2][1] == 1797456900 && out[2][2] == 84900;
}

(:test)
function zmCompactEveRestAndSummer(logger as Logger) as Boolean {
    var fri = Zmanim.compact(ZmanimFixtures.answer("2026-12-18", [
        ZmanimFixtures.row("CANDLE_LIGHTING", "2026-12-18T16:19:00+02:00", "16:19"),
        ZmanimFixtures.row("SHKIA", "2026-12-18T16:59:00+02:00", "16:59")]));
    var sat = Zmanim.compact(ZmanimFixtures.answer("2026-12-19", [
        ZmanimFixtures.row("SHABBAT_ENDS", "2026-12-19T17:22:00+02:00", "17:22")]));
    var summer = Zmanim.compact(ZmanimFixtures.answer("2027-06-18", [
        ZmanimFixtures.row("CHATZOT_HALAYLA", "2027-06-19T00:41:00+03:00", "00:41")]));
    return fri[0][0] == 12 && fri[0][1] == 1797603540 && fri[0][2] == 58740 && Zmanim.isWindow(12)
        && fri[1][0] == 14 && fri[1][1] == 1797605940 && !Zmanim.isWindow(14)
        && sat[0][0] == 17 && sat[0][1] == 1797693720 && Zmanim.isWindow(17)
        && summer[0][0] == 20 && summer[0][1] == 1813354860 && summer[0][2] == 2460;
}

(:test)
function zmCompactNullsAndErrors(logger as Logger) as Boolean {
    var nulls = Zmanim.compact(ZmanimFixtures.answer("2026-12-16", [ZmanimFixtures.row("NETZ", null, null)]));
    var err = {"error" => {"code" => "INVALID_KEY", "message" => "x"}};
    return nulls[0][0] == 2 && nulls[0][1] == null && nulls[0][2] == null
        && Zmanim.compact(err) == null
        && Zmanim.compact(ZmanimFixtures.answer("2026-12-16", [ZmanimFixtures.row("NOPE", null, null)])) == null
        && "INVALID_KEY".equals(Zmanim.errorCode(err))
        && Zmanim.errorCode(null) == null && Zmanim.errorCode("text") == null;
}
```

- [ ] **Step 2: Run on venu441mm; expect compile failure.**
- [ ] **Step 3: Implement the functions above in `glance/source-round/Zmanim.mc`** (imports: Application, Lang, Time, Time.Gregorian, Math).
- [ ] **Step 4: Run on venu441mm; expected PASS.** Also build instinct3solar45mm tests: PASS (no Venu code there).
- [ ] **Step 5: Commit** "Venu zmanim: read FamCal's day answer".

---

### Task 4: Zmanim places

**Files:**
- Modify: `glance/source-round/Zmanim.mc`; Test: `glance/test-round/ZmanimTests.mc`

**Interfaces:**
- Consumes: `ZmanimTowns.SLUGS/LATS/LONS` (Task 2).
- Produces:
  - `const TOWN_KM = 3.0d, MATCH_KM = 2.0d, SHOW_KM = 10.0d;`
  - A place is `[slug as String or Null, lat as Double, lon as Double]`.
  - `function distanceKm(lat1 as Double, lon1 as Double, lat2 as Double, lon2 as Double) as Double`: equirectangular, R = 6371 km, cosine of the mean latitude.
  - `function placeFor(lat as Double, lon as Double) as Array`: the nearest town within `TOWN_KM` → `[slug, townLat, townLon]` (town coordinates as Doubles), else `[null, lat, lon]`.
  - `function matches(dayPlace as Array, want as Array) as Boolean`: both towns with equal slugs; or both points within `MATCH_KM`. A town and a point never match.
  - `function showable(dayPlace as Array, lat as Double, lon as Double) as Boolean`: within `SHOW_KM` of the day place's coordinates.
  - `function params(place as Array, iso as String) as Dictionary<String, String>`: town → `{"city", "date", "community" => "sephardi"}`; point → `{"lat" => lat.format("%.4f"), "lon" => …, "date", "community" => "sephardi"}`.

- [ ] **Step 1: Write the failing tests** (`H = [32.4618d, 35.0455d]`; 1 km of latitude = 0.0089932°):

```monkeyc
(:test)
function zmPlaces(logger as Logger) as Boolean {
    var d = Zmanim.distanceKm(32.4618d, 35.0455d, 32.5688d, 34.9543d);
    var near = Zmanim.placeFor(32.4618d + 0.026080d, 35.0455d);   // 2.9 km north of Harish
    var far = Zmanim.placeFor(32.4618d + 0.027879d, 35.0455d);    // 3.1 km north
    return (d - 14.652d).abs() < 0.01d
        && "harish".equals(Zmanim.placeFor(32.4618d, 35.0455d)[0])
        && "harish".equals(near[0]) && (near[1] - 32.4618d).abs() < 0.00005d
        && far[0] == null && far[1] == 32.4618d + 0.027879d
        && "bnei-brak".equals(Zmanim.placeFor(32.0815d, 34.8300d)[0])  // 0.37 km from Bnei Brak, 1.82 from Ramat Gan
        && Zmanim.placeFor(40.7143d, -74.0060d)[0] == null;
}

(:test)
function zmMatchAndShow(logger as Logger) as Boolean {
    var town = ["harish", 32.4618d, 35.0455d];
    var point = [null, 32.4618d, 35.0455d];
    return Zmanim.matches(town, ["harish", 32.4618d, 35.0455d])
        && !Zmanim.matches(town, ["zichron-yaakov", 32.5688d, 34.9543d])
        && !Zmanim.matches(town, point) && !Zmanim.matches(point, town)
        && Zmanim.matches(point, [null, 32.4618d + 0.017087d, 35.0455d])    // 1.9 km
        && !Zmanim.matches(point, [null, 32.4618d + 0.018886d, 35.0455d])   // 2.1 km
        && Zmanim.showable(town, 32.4618d + 0.089033d, 35.0455d)            // 9.9 km
        && !Zmanim.showable(town, 32.4618d + 0.090831d, 35.0455d);          // 10.1 km
}

(:test)
function zmParams(logger as Logger) as Boolean {
    var t = Zmanim.params(["harish", 32.4618d, 35.0455d], "2026-12-17");
    var p = Zmanim.params([null, 32.46181234d, 35.0455d], "2026-12-17");
    return t.size() == 3 && "harish".equals(t["city"]) && "2026-12-17".equals(t["date"]) && "sephardi".equals(t["community"])
        && p.size() == 4 && "32.4618".equals(p["lat"]) && "35.0455".equals(p["lon"])
        && "2026-12-17".equals(p["date"]) && "sephardi".equals(p["community"]);
}
```

- [ ] **Step 2: Run on venu441mm; expect compile failure.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run on venu441mm; expected PASS.**
- [ ] **Step 5: Commit** "Venu zmanim: town or point, and when a stored day still fits".

---

### Task 5: Zmanim days

**Files:**
- Modify: `glance/source-round/Zmanim.mc`; Test: `glance/test-round/ZmanimTests.mc`, `glance/test-round/ZmanimFixtures.mc`
- Create: `glance/test-round/ZmanimTestStore.mc`

**Interfaces:**
- Produces:
  - A day is `[iso as String, place as Array, rows as Array<Array>]`; Storage `zm` holds an Array of days sorted by date, at most one per date.
  - `const STORE_KEY = "zm", LOC_KEY = "loc", DAYS_AHEAD = 6, PER_RUN = 3;`
  - `function isoShift(iso as String, k as Number) as String`: calendar arithmetic through a UTC-noon `Gregorian.moment` and `Gregorian.utcInfo`, so DST never skips a day.
  - `function todayIso() as String`: `Parasha.isoFromInfo(Gregorian.info(Time.now(), Time.FORMAT_SHORT))`.
  - `function lastAt(rows as Array<Array>) as Number?`: the largest non-null `at`.
  - `function find(days as Array, iso as String) as Array?`
  - `function put(days as Array, day as Array) as Array`: replaces the same date or inserts in date order.
  - `function prune(days as Array, todayIso as String, nowSec as Number) as Array`: drops dates before yesterday, yesterday once `lastAt <= nowSec` (or null), and dates after today + `DAYS_AHEAD`. Compare dates with `Parasha.rdFromIso`.
  - `function toFetch(days as Array, want as Array, todayIso as String) as Array<String>`: today … today + 6 in order, those with no stored day or a stored day that doesn't `matches(want)`, first `PER_RUN` only.
  - `function missingSoon(days as Array, want as Array, todayIso as String) as Boolean`: today's or tomorrow's day missing or not matching.
  - `function nextIndex(rows as Array<Array>, nowSec as Number) as Number?`: the row with the smallest `at > nowSec` (nulls skipped), not the first in list order.
  - `function pick(days as Array, nowSec as Number, todayIso as String, lat as Double, lon as Double) as Array?` → `[day, nextIdx]`. Only days `showable` from here count. Yesterday if its `lastAt > now`; else today if its `lastAt > now`; else, if today exists, tomorrow when present, otherwise today (nextIdx null); null when today is missing (a lone tomorrow is never shown).
  - `function initialTop(nextIdx as Number?, count as Number) as Number`: `nextIdx - 1` (0 when nextIdx is 0; the end when null), clamped by `clampTop`.
  - `function clampTop(top as Number, count as Number) as Number`: into `[0, max(0, count - 5)]`.
  - `function load() as Array` (Storage `zm`, `[]` if absent or not an Array), `save(days as Array) as Void`, `position() as Array<Double>?` (Storage `loc` when an Array of 2 numbers, else null).
  - `ZmanimTestStore` (`(:test)`): `save() as Array` / `restore(saved as Array) as Void` for Storage keys `zm` and `loc` (delete when the saved value was null).
  - `ZmanimFixtures.rows(ats as Array) as Array<Array>`: stored rows `[[i, ats[i], 0], …]` with key index i.

- [ ] **Step 1: Write the failing tests**:

```monkeyc
(:test)
function zmIsoShift(logger as Logger) as Boolean {
    return "2027-01-01".equals(Zmanim.isoShift("2026-12-31", 1)) && "2027-02-28".equals(Zmanim.isoShift("2027-03-01", -1))
        && "2028-02-29".equals(Zmanim.isoShift("2028-03-01", -1)) && "2026-12-23".equals(Zmanim.isoShift("2026-12-17", 6));
}

(:test)
function zmPruneAndPut(logger as Logger) as Boolean {
    var h = ["harish", 32.4618d, 35.0455d];
    var now = 1000000;
    var days = [["2026-12-15", h, ZmanimFixtures.rows([now + 1])], ["2026-12-16", h, ZmanimFixtures.rows([now - 5, now + 60])],
        ["2026-12-17", h, ZmanimFixtures.rows([now])], ["2026-12-23", h, ZmanimFixtures.rows([now])], ["2026-12-24", h, ZmanimFixtures.rows([now])]];
    var kept = Zmanim.prune(days, "2026-12-17", now);
    var gone = Zmanim.prune([["2026-12-16", h, ZmanimFixtures.rows([now - 5])]], "2026-12-17", now);
    var put = Zmanim.put([["2026-12-17", h, []], ["2026-12-19", h, []]], ["2026-12-18", h, []]);
    var replaced = Zmanim.put(put, ["2026-12-17", [null, 1.0d, 2.0d], []]);
    return kept.size() == 3 && "2026-12-16".equals(kept[0][0]) && "2026-12-23".equals(kept[2][0]) && gone.size() == 0
        && put.size() == 3 && "2026-12-18".equals(put[1][0])
        && replaced.size() == 3 && replaced[0][1][0] == null;
}

(:test)
function zmToFetch(logger as Logger) as Boolean {
    var h = ["harish", 32.4618d, 35.0455d];
    var days = [["2026-12-17", h, []], ["2026-12-18", [null, 32.4618d, 35.0455d], []]];
    var list = Zmanim.toFetch(days, h, "2026-12-17");
    var full = [] as Array;
    for (var k = 0; k <= 6; k++) { full.add([Zmanim.isoShift("2026-12-17", k), h, []]); }
    return list.size() == 3 && "2026-12-18".equals(list[0]) && "2026-12-20".equals(list[2])
        && Zmanim.toFetch(full, h, "2026-12-17").size() == 0
        && Zmanim.missingSoon(days, h, "2026-12-17") && !Zmanim.missingSoon(full, h, "2026-12-17");
}

(:test)
function zmPickAcrossMidnight(logger as Logger) as Boolean {
    var h = ["harish", 32.4618d, 35.0455d];
    var lat = 32.4618d; var lon = 35.0455d; var now = 1000000;
    var y = ["2026-12-16", h, ZmanimFixtures.rows([now - 600, now + 120])];   // summer: its 00:xx row still ahead
    var yDone = ["2026-12-16", h, ZmanimFixtures.rows([now - 600, now - 60])];
    var t = ["2026-12-17", h, ZmanimFixtures.rows([now - 60, now + 30, now + 600])];
    var tDone = ["2026-12-17", h, ZmanimFixtures.rows([now - 600, now - 1])];   // winter: 23:4x passed
    var m = ["2026-12-18", h, ZmanimFixtures.rows([now + 3600])];
    var a = Zmanim.pick([y, t], now, "2026-12-17", lat, lon);
    var b = Zmanim.pick([yDone, t], now, "2026-12-17", lat, lon);
    var c = Zmanim.pick([tDone, m], now, "2026-12-17", lat, lon);
    var d = Zmanim.pick([tDone], now, "2026-12-17", lat, lon);
    return a[0] == y && a[1] == 1
        && b[0] == t && b[1] == 1
        && c[0] == m && c[1] == 0
        && d[0] == tDone && d[1] == null
        && Zmanim.pick([m], now, "2026-12-17", lat, lon) == null
        && Zmanim.pick([t], now, "2026-12-17", lat + 0.090831d, lon) == null
        && Zmanim.pick([t], now, "2026-12-17", lat + 0.089033d, lon)[0] == t;
}

(:test)
function zmNextAndTop(logger as Logger) as Boolean {
    var rows = [[0, 900, 0], [1, 1050, 0], [2, null, 0], [3, 1010, 0]];
    return Zmanim.nextIndex(rows, 1000) == 3 && Zmanim.nextIndex(rows, 2000) == null;
}

(:test)
function zmTopClamps(logger as Logger) as Boolean {
    return Zmanim.initialTop(null, 16) == 11 && Zmanim.initialTop(0, 16) == 0 && Zmanim.initialTop(6, 16) == 5
        && Zmanim.initialTop(15, 16) == 11 && Zmanim.initialTop(2, 3) == 0
        && Zmanim.clampTop(-4, 16) == 0 && Zmanim.clampTop(14, 16) == 11 && Zmanim.clampTop(3, 4) == 0;
}

// A full week of the largest days fits one Storage value.
(:test)
function zmWeekFitsStorage(logger as Logger) as Boolean {
    var saved = ZmanimTestStore.save();
    var days = [] as Array;
    for (var k = -1; k <= 6; k++) {
        var rows = [] as Array;
        for (var i = 0; i < 17; i++) { rows.add([i, 1797413700 + i * 3600, 86340]); }
        days.add([Zmanim.isoShift("2026-12-17", k), ["zichron-yaakov", 32.5688d, 34.9543d], rows]);
    }
    Zmanim.save(days);
    var back = Zmanim.load();
    ZmanimTestStore.restore(saved);
    return back.size() == 8 && back[7][2].size() == 17;
}
```

- [ ] **Step 2: Run on venu441mm; expect compile failure.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run on venu441mm; expected PASS.**
- [ ] **Step 5: Commit** "Venu zmanim: which days to keep, fetch and show".

---

### Task 6: The key and the background chain

**Files:**
- Create: `glance/source-round/ZmanimService.mc`, `glance/resources-private.example/properties.xml`, `glance/test-round/ZmanimServiceTests.mc`
- Modify: `glance/source-round/Zmanim.mc` (`apiKey`, `syncIfMissing`), `glance/source-round/Hooks.mc` (`service()` returns `new ZmanimService()`), `glance/monkey.jungle` (`round.resourcePath` gains `;resources-private`), `.gitignore` (`glance/resources-private/`), `README.md` (Build: the key file)
- Local only, never committed: `glance/resources-private/properties.xml` (copy of the example, empty key)

**Interfaces:**
- Consumes: Tasks 1, 3–5.
- Produces:
  - `Zmanim.BASE_URL = "https://zehayom.app/api/v1/"` (the one place the address lives).
  - Property `famcalKey` (type string, empty in the example): `<properties><property id="famcalKey" type="string"></property></properties>`.
  - `Zmanim.apiKey() as String?`: `Application.Properties.getValue("famcalKey")` in try/catch (an undefined property throws when the private file is absent); null or `""` → null. The catch logs `famcal key unreadable`.
  - `Zmanim.syncIfMissing() as Void` (foreground, app open): with a key and a `position()`, when `missingSoon(load(), placeFor(pos), todayIso())` → log `famcal soon` and, in try/catch, `Parasha.registerSoon(Background.getTemporalEventRegisteredTime())`.
  - `(:background) class ZmanimService extends ParashaService`:
    - `function finish(result as Boolean?) as Void`: keeps `result`, then `run()`.
    - `function run() as Void`: no key → log `famcal no key`, `exitWith`; no position → `famcal no position`, `exitWith`. Else prunes and saves the stored days, takes `toFetch` for `placeFor(position)`; empty → `famcal up to date`, `exitWith`; else requests the first.
    - `function key() as String?` → `Zmanim.apiKey()`; `function request(params as Dictionary, headers as Dictionary) as Void` → `Communications.makeWebRequest(Zmanim.BASE_URL + "day", params, {:method => GET, :headers => headers, :responseType => JSON}, method(:onDay))`; `function exitWith(result as Boolean?) as Void` → `Background.exit(result)`. Tests override these three.
    - Each request logs `famcal ask <date> <slug or "point">` (never coordinates, never headers).
    - `function onDay(code as Number, data as Dictionary or String or Null) as Void`: logs `famcal <code> [<errorCode>] mem <used>/<total>`; on 200 with a Dictionary whose `"date"` equals the asked date and a non-null `compact`, stores the day (`load`, `put`, `save`), logs `famcal stored <date> rows <n>`, requests the next date or exits. Anything else (error status, Bluetooth error, date mismatch → `famcal date mismatch`, no rows → `famcal bad answer`) stops the chain and exits.
    - Exits exactly once per run with `true` if a day was stored, else the parasha's `result`.

- [ ] **Step 1: Write the failing tests** `glance/test-round/ZmanimServiceTests.mc`:

```monkeyc
(:test)
class FakeZmanimService extends ZmanimService {
    var requests = [] as Array<Dictionary>;
    var headers = null as Dictionary?;
    var exits = 0;
    var exitValue = null as Boolean?;
    var fakeKey = "test-key" as String?;
    function initialize() { ZmanimService.initialize(); }
    function key() as String? { return fakeKey; }
    function request(params as Dictionary, h as Dictionary) as Void { requests.add(params); headers = h; }
    function exitWith(result as Boolean?) as Void { exits++; exitValue = result; }
}

(:test)
module ZmanimServiceSetup {
    // Harish position, empty zmanim store.
    function harish() as Void {
        Application.Storage.setValue(Zmanim.LOC_KEY, [32.4618d, 35.0455d]);
        Application.Storage.deleteValue(Zmanim.STORE_KEY);
    }
    function answer(iso as String) as Dictionary {
        return ZmanimFixtures.answer(iso, [ZmanimFixtures.row("CHATZOT", iso + "T11:35:00+02:00", "11:35")]);
    }
}

(:test)
function zmServiceFetchesThreeByTown(logger as Logger) as Boolean {
    var saved = ZmanimTestStore.save();
    ZmanimServiceSetup.harish();
    var today = Zmanim.todayIso();
    var s = new FakeZmanimService();
    s.finish(null);
    var first = s.requests.size() == 1 && "harish".equals(s.requests[0]["city"]) && today.equals(s.requests[0]["date"])
        && "Bearer test-key".equals(s.headers["Authorization"]);
    s.onDay(200, ZmanimServiceSetup.answer(today));
    s.onDay(200, ZmanimServiceSetup.answer(Zmanim.isoShift(today, 1)));
    s.onDay(200, ZmanimServiceSetup.answer(Zmanim.isoShift(today, 2)));
    var ok = first && s.requests.size() == 3 && Zmanim.isoShift(today, 1).equals(s.requests[1]["date"])
        && s.exits == 1 && s.exitValue == true && Zmanim.load().size() == 3;
    ZmanimTestStore.restore(saved);
    return ok;
}

(:test)
function zmServiceStopsOnError(logger as Logger) as Boolean {
    var saved = ZmanimTestStore.save();
    ZmanimServiceSetup.harish();
    var s = new FakeZmanimService();
    s.finish(null);
    s.onDay(401, {"error" => {"code" => "INVALID_KEY", "message" => "x"}});
    var ok = s.requests.size() == 1 && s.exits == 1 && s.exitValue == null && Zmanim.load().size() == 0;
    ZmanimTestStore.restore(saved);
    return ok;
}

(:test)
function zmServiceStopsOnBleError(logger as Logger) as Boolean {
    var saved = ZmanimTestStore.save();
    ZmanimServiceSetup.harish();
    var s = new FakeZmanimService();
    s.finish(true);
    s.onDay(200, ZmanimServiceSetup.answer(Zmanim.todayIso()));
    s.onDay(-104, null);
    var ok = s.requests.size() == 2 && s.exits == 1 && s.exitValue == true && Zmanim.load().size() == 1;
    ZmanimTestStore.restore(saved);
    return ok;
}

(:test)
function zmServiceDateMismatch(logger as Logger) as Boolean {
    var saved = ZmanimTestStore.save();
    ZmanimServiceSetup.harish();
    var s = new FakeZmanimService();
    s.finish(null);
    s.onDay(200, ZmanimServiceSetup.answer("2001-01-01"));
    var ok = s.exits == 1 && Zmanim.load().size() == 0;
    ZmanimTestStore.restore(saved);
    return ok;
}

(:test)
function zmServiceNoKeyNoPositionUpToDate(logger as Logger) as Boolean {
    var saved = ZmanimTestStore.save();
    ZmanimServiceSetup.harish();
    var noKey = new FakeZmanimService();
    noKey.fakeKey = null;
    noKey.finish(false);
    Application.Storage.deleteValue(Zmanim.LOC_KEY);
    var noPos = new FakeZmanimService();
    noPos.finish(null);
    ZmanimServiceSetup.harish();
    var today = Zmanim.todayIso();
    var h = Zmanim.placeFor(32.4618d, 35.0455d);
    var full = [] as Array;
    for (var k = 0; k <= 6; k++) { full.add([Zmanim.isoShift(today, k), h, ZmanimFixtures.rows([Time.now().value() + 3600])]); }
    Zmanim.save(full);
    var fresh = new FakeZmanimService();
    fresh.finish(true);
    var ok = noKey.requests.size() == 0 && noKey.exits == 1 && noKey.exitValue == false
        && noPos.requests.size() == 0 && noPos.exits == 1
        && fresh.requests.size() == 0 && fresh.exits == 1 && fresh.exitValue == true;
    ZmanimTestStore.restore(saved);
    return ok;
}
```

- [ ] **Step 2: Run on venu441mm; expect compile failure.**
- [ ] **Step 3: Implement** the service, `apiKey`, `syncIfMissing`, the property files, jungle, `.gitignore`, README Build lines: "Zmanim on the Venu need a FamCal API key: copy `glance/resources-private.example/` to `glance/resources-private/` and put the key in `properties.xml`. That folder is gitignored; without it the app builds and shows sunrise and sunset." Call `Zmanim.syncIfMissing()` from the Venu `Hooks.initialView()` after `SunTimes.location()` (still returning `[new DetailView()]` until Task 8).
- [ ] **Step 4: Run** glance/ on venu441mm and instinct3solar45mm, face/ on venu441mm: PASS. Build the Venu once with `glance/resources-private/` moved aside: it must still compile; move it back. `git status` must not list `glance/resources-private/`.
- [ ] **Step 5: Commit** "Venu zmanim: fetch the week from FamCal in the background".

---

### Task 7: Names

**Files:**
- Create: `glance/resources-round/strings/zmanim.xml`, `glance/source-round/ZmanimNames.mc`, `glance/test-round/ZmanimRenderTests.mc`

**Interfaces:**
- Produces:
  - String ids `Zm_<KEY>` for all 21 keys (the spec's full names, exactly as in its table) and `ZmShort_<KEY>` for SOF_SHMA_MGA, SOF_SHMA_GRA, PLAG_HALACHA_BERURA, PLAG_YALKUT_YOSEF, TZEIT_LECHUMRA (the spec's shorter forms).
  - `module ZmanimNames { const NAME_MAX = 209; function full(idx as Number) as String; function short(idx as Number) as String?; function fit(dc as Dc, idx as Number, bold as Boolean, width as Number) as Array; }`; `fit` returns `[text, font]` for the first of: full at 28, 26, 24, then short at 28, 26, 24, whose width ≤ `NAME_MAX * width / 390`, in `RoundText.BOLD` or `RoundText.REGULAR` via `RoundText.font`; the last option when none fits.

- [ ] **Step 1: Write the failing test**:

```monkeyc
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
```

- [ ] **Step 2: Run on venu441mm; expect failure.**
- [ ] **Step 3: Implement** the strings file and the module.
- [ ] **Step 4: Run on venu441mm; expected PASS.**
- [ ] **Step 5: Commit** "Venu zmanim: Hebrew names that fit a row".

---

### Task 8: The screen

**Files:**
- Modify: `glance/source-round/DetailView.mc`, `glance/source-round/Hooks.mc` (`initialView()` returns `[view, new DetailDelegate(view)]`)
- Create: `glance/source-round/DetailDelegate.mc`
- Test: `glance/test-round/ZmanimRenderTests.mc`

**Interfaces:**
- Consumes: `Zmanim.pick/position/load/todayIso/isWindow/initialTop/clampTop/nextIndex`, `ZmanimNames.fit`, `SunTimes.format`.
- Produces:
  - `DetailView` public fields `top as Number`, `count as Number` (rows in the shown list, 0 on the fallback screen), `shown as String?` (the shown day's date); `function scroll(rows as Number) as Void` (`top = Zmanim.clampTop(top + rows, count)`, then `WatchUi.requestUpdate()`).
  - `onUpdate`: rims and Gregorian line as today. With `position()` and a `pick(...)`: when the day's date differs from `shown`, `top = initialTop(next, count)` and `shown = date`; draw rows `top … top+4` as the Global Constraints say, the time from `local` via `SunTimes.format` (null → `--:--`). Without: exactly today's sunrise/sunset drawing, `count = 0`, `shown = null`.
  - `onShow`/`onHide`: a one-shot `Timer.Timer` armed to the next minute boundary (`(60 - clock.sec) * 1000` ms), re-armed in its callback, which calls `WatchUi.requestUpdate()`; stopped in `onHide`.
  - `class DetailDelegate extends WatchUi.BehaviorDelegate { function initialize(view as DetailView); onNextPage → view.scroll(4), true; onPreviousPage → view.scroll(-4), true; }`. Back is not handled (swipe right still closes the app).

- [ ] **Step 1: Write the failing tests** (in `ZmanimRenderTests.mc`):

```monkeyc
(:test)
function zmDetailScrollsToEnd(logger as Logger) as Boolean {
    var saved = ZmanimTestStore.save();
    var w = System.getDeviceSettings().screenWidth;
    var dc = GlanceTestSupport.dc(w, System.getDeviceSettings().screenHeight);
    var now = Time.now().value();
    var ats = [] as Array;
    for (var i = 0; i < 16; i++) { ats.add(now - 3 * 3600 + 60 + i * 1800); }   // rows 0-5 past, row 6 next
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
    ZmanimTestStore.restore(saved);
    return opened && end && start && fallback;
}
```

- [ ] **Step 2: Run on venu441mm; expect failure.**
- [ ] **Step 3: Implement** the view, delegate and hook.
- [ ] **Step 4: Run** glance/ on both devices (Instinct `DetailView` untouched; `glanceAndDetailRender` still passes on both). Expected: PASS.
- [ ] **Step 5: Commit** "Venu zmanim: the day's list on the app screen".

---

### Task 9: Whole-build verification and the live check (controller)

- [ ] **Step 1:** Full suites: `glance/` and `face/` on venu441mm and instinct3solar45mm, all PASS.
- [ ] **Step 2:** Release builds (`-r`) of `glance/` on both devices and `face/` on both; no warnings new to this branch.
- [ ] **Step 3:** Build the Venu with `glance/resources-private/` absent; it compiles. Restore it.
- [ ] **Step 4 (needs the user's key in `glance/resources-private/properties.xml`):** run the Venu release build in the simulator, open the app, let the one-off event fire (or trigger the background event from the simulator's menu, closing the menu afterwards). Expected in the simulator console: `famcal ask <today> <town or point>`, `famcal 200 mem …`, `famcal stored … rows 15+`, three days, then the list on screen. Compare one day's times with FamCal's Mini App for Harish.
- [ ] **Step 5:** Independent whole-branch review (most capable model). Fix valid findings.
- [ ] **Step 6:** Commit; push the branch `venu-zmanim` (not main). Main gets it after the user confirms on the watch.
