# Zmanim in the Venu app — design

Date: 2026-12-16. Builds on the glance app (`glance/`) and its parasha service (`common/source/Parasha.mc`).

## What the user asked for

- "Can we make the app itself show more zmanim than just sunrise and sunset? kinda like famcal does?"
- "famcal is my own app ... already does everything, has an api." It is read-only for us: its code at `~/development/famcalbot` is read, never changed.
- On approach A (the watch asks FamCal's API, through the phone): "ok check that everything figures. do for venu for now."
- On the height question (FamCal's town rule or the height at the exact spot): "ok b", that is, ask by town wherever the watch is in one of FamCal's Israeli towns, so the watch matches the bot and the Mini App.

"The app" is the Hebrew Date watch-app's detail screen, opened from its glance. Today it shows the Hebrew date and the parasha along the rims, the Gregorian date under 12, and sunrise and sunset in the middle.

## Approaches

- **A. FamCal's API through the phone (chosen by the user).** The app's background job asks `zehayom.app/api/v1/day` (FamCal is now ZeHayom) for each day's zmanim and keeps a week on the watch. The times are FamCal's own (same engine, rules and community as its bot and Mini App), so the watch and FamCal never disagree, and a rule fix in FamCal reaches the watch with no new build. Cost: the phone must be in reach now and then, and one request per day of data.
- **B. Port FamCal's rules to the watch.** Works with no phone at all, but it copies FamCal's engine: about 20 rules, three communities, Israeli point heights from a terrain map that cannot fit on a watch. Two copies of the rules would drift apart. Rejected.
- **C. Fetch only while the screen is open.** Simpler, with no background work, but the phone must be in reach at that moment, every opening waits on Bluetooth, and nothing works offline. Rejected; the app already fetches the parasha in the background.

## Feasibility (checked 2026-12-16)

Checked in the SDK 9.2.0 docs and device files, FamCal's code (read only) and this repo; each fact was re-checked by a second reader.

- **Request.** `Communications.makeWebRequest` sends a GET with `:headers` `{"Authorization" => "Bearer fcj_…"}` and parses JSON, as the Hebcal fetch does today. It travels over Bluetooth to Garmin Connect on the phone. FamCal answers `application/json`. A request with no `Origin` header (the watch's) is allowed for a key without origins.
- **Size.** One `/day` answer is about 2.8–3.2 KB (15–16 rows). Parsed, that is about 10 KB at worst, against 64 KB for the Venu's background job.
- **Time.** Garmin stops a background job 30 s after it starts, with waiting counted. Requests must go one after another (start the next in the previous one's callback), never in parallel.
- **Scheduling.** An app has one timer for its background job, at most every 5 minutes, shared with the parasha fetch. On app start, a one-off event registered with a `Moment` may fire at once (the 5-minute wait is cleared for watch-apps).
- **Storage.** The background job may write `Application.Storage` (API 3.2+; the app requires 4.2). The safe limit is 8 KB per value (the docs also say 32 KB; we keep to 8).
- **No range endpoint.** `/day` gives one date. A week means 7 requests, well within FamCal's 300 a minute.
- **Strict parameters.** Any unknown parameter, a cache-buster included, is a 400 `UNKNOWN_PARAMETER`.
- **Input.** The Venu 4 41 mm has two buttons (select, back) and no up/down buttons. Swipe up and down reach a `BehaviorDelegate` as `onNextPage`/`onPreviousPage`, and swipe right is Back (the device file says so). The app's screen has no input delegate today.
- **Towns.** `/day` takes exactly one of `city=<slug>` or `lat`+`lon` (both or neither is a 400 `INVALID_PLACE`; a slug it doesn't know is a 400 `UNKNOWN_CITY`). FamCal's town list is `famcalbot/src/site/cities.ts`: plain data, 51 Israeli towns (country `IL`), each with a GeoNames point to 4 decimals and its highest ground. That height comes from the bot's own rule (a 5×5 grid over the town's OpenStreetMap box, held to 3 km around the point, highest of the 25; `scripts/build-city-heights.ts`). Slugs never change and rows are only added.
- **Fit.** About 175 px is free between the Gregorian line and the parasha rim: 5 rows at a 35 px pitch. A label may be about 209 px wide beside a time (measured with the watch's Noto Sans Hebrew and Roboto Condensed fonts).

## What FamCal returns (community Sephardi, Israel)

Rows come in a fixed order (FamCal's `ZMAN_KEYS`), not by clock time:

`ALOT, MISHEYAKIR, NETZ, SOF_SHMA_MGA, SOF_SHMA_GRA, SOF_TFILA, CHATZOT, MINCHA_GEDOLA, MINCHA_KETANA, PLAG_HALACHA_BERURA, PLAG_YALKUT_YOSEF, [CANDLE_LIGHTING], SHKIA, TZEIT, TZEIT_LECHUMRA, [end row], CHATZOT_HALAYLA`

- 15 rows on a weekday. An eve (Friday, erev chag) adds `CANDLE_LIGHTING`. A rest day adds an end row in `SHABBAT_ENDS`' place: `SHABBAT_ENDS`, `YOM_TOV_ENDS` or `SHABBAT_YOM_TOV_ENDS`. When two rest days run together, the first gets `CANDLE_LIGHTING_NOT_BEFORE`.
- Each row has `at` (ISO 8601 with the place's offset), `local` ("hh:mm", the place's clock), or both null where the sun makes no such time (not expected in Israel; handled anyway).
- `CHATZOT_HALAYLA` is last, and in summer its `local` reads 00:xx: it falls after midnight.
- Abroad the Sephardi set has the same keys. The numbers differ (sea level, end of Shabbat by the sun's angle), and so do the Yom Tov days.

## Design

### The screen

Mock-up, Wednesday 11:20 (times illustrative):

```
        ו׳ טבת תשפ״ז          ← top rim, unchanged
          ד׳ 16.12            ← Gregorian line, unchanged
   09:54     סוף זמן תפילה    ← past: dim grey
   11:35         חצות היום    ← next: white, bold
   12:00        מנחה גדולה    ← later: light grey
   14:32         מנחה קטנה
   15:35    פלג הלכה ברורה
         פרשת ויגש            ← bottom rim, unchanged
```

- The middle of the screen becomes the day's zmanim in place of the sunrise/sunset pair. The rims and the Gregorian line stay as they are.
- **Rows:** 5 visible, at a 35 px pitch from y = 126 (390 px screen; everything scales with the width). The name is right-aligned at x = 342 in Noto Sans Hebrew Regular 28. The time is left-aligned at x = 52 in Roboto Condensed Bold 30, as the screen's other digits are. Name and time are drawn as two pieces (Noto Sans Hebrew has no digits).
- **Which day:** the civil day of the next zman. The list runs to `CHATZOT_HALAYLA`, so after tzeit it stays on today's list until that row passes, then turns to tomorrow's with עלות השחר next. Yesterday's list is kept until its 00:xx midnight row has passed.
- **On opening:** the list is scrolled so the next zman sits in row 2, with the last past zman above it, or in row 1 before the day's first zman.
- **Colours:**
  - Past rows: dim grey `#5A5A5A`.
  - Later rows: light grey `#BBBBBB` (the Gregorian line's grey).
  - The next row: white, with the name in bold.
  - The window rows (candle lighting and the end of Shabbat or Yom Tov) are in the parasha's orange `#FFAA00`, as FamCal accents them. They are bold when next and dim grey once past.
- **Scrolling:** swipe up shows later rows and swipe down earlier ones, 4 rows per swipe with one row kept for context, stopping at the ends. Swipe right still closes the app.
- **Time:** shown from FamCal's `local` (the place's own clock), formatted 24 h or 12 h per the watch setting (`SunTimes.format`). A null time shows `--:--`. "Next" is decided by the instant (`at`) against the watch's clock, so it does not depend on the watch's time zone.
- **Refresh:** the screen redraws once a minute while open, so the next-zman mark moves on time, and at once when new data arrives. When the list's day changes while the screen is open (the midnight row passes), the list re-centres on the new next zman.
- **No data:** with no list for here, the screen is exactly today's sunrise/sunset screen (the watch's own calculation). That covers no key, no position yet, the first fetch still on its way, and a position far from the stored lists.

### Names

Names are the watch's own, keyed by FamCal's `key`, in a strings resource. They are not taken from the API's `name`, which carries parentheses (bidi trouble on the watch) and is longer than a row.

The user's rule from the face applies: never abbreviate, shrink the font first. Each row tries the full name at 28, 26 and then 24 px, and only then its shorter form at those sizes. The highlighted (bold) row does the same in bold.

| key | full name (FamCal's, without parentheses) | shorter form, used only when the full one cannot fit |
|---|---|---|
| ALOT | עלות השחר | |
| MISHEYAKIR | זמן טלית ותפילין | |
| NETZ | הנץ החמה | |
| SOF_SHMA_MGA | סוף זמן קריאת שמע מג״א | סוף זמן ק״ש מג״א |
| SOF_SHMA_GRA | סוף זמן קריאת שמע גר״א | סוף זמן ק״ש גר״א |
| SOF_TFILA | סוף זמן תפילה | |
| CHATZOT | חצות היום | |
| MINCHA_GEDOLA | מנחה גדולה | |
| MINCHA_KETANA | מנחה קטנה | |
| PLAG_HALACHA_BERURA | פלג המנחה הלכה ברורה | פלג הלכה ברורה |
| PLAG_YALKUT_YOSEF | פלג המנחה ילקוט יוסף | פלג ילקוט יוסף |
| PLAG_GRA | פלג המנחה | |
| CANDLE_LIGHTING | הדלקת נרות | |
| CANDLE_LIGHTING_NOT_BEFORE | הדלקת נרות אחרי | |
| SHKIA | שקיעה | |
| TZEIT | צאת הכוכבים | |
| TZEIT_LECHUMRA | צאת הכוכבים לחומרא | צה״כ לחומרא |
| SHABBAT_ENDS | צאת השבת | |
| YOM_TOV_ENDS | צאת החג | |
| SHABBAT_YOM_TOV_ENDS | צאת השבת והחג | |
| CHATZOT_HALAYLA | חצות הלילה | |

Measured: the five long full names need 220–307 px at 24 px against about 209, so they always take the shorter form. Every other name fits at 28 px, or at 26 px in bold. A key the watch does not know (one FamCal adds later) is left out of the list and logged.

### The place: town or point (the user's choice)

FamCal counts a place's height two ways in Israel. The bot and the Mini App count the town's highest point (Rav Ovadia's rule: one time for the whole town). The API, given bare coordinates, counts the ground at that point, because a point carries no town outline; for the town rule its docs say to pass the city. The difference is up to about 2 minutes in a hilly town and flips some rounded minutes. The user chose the town rule, so the watch matches the bot.

- **The watch's town list:** the 51 Israeli towns from FamCal's `cities.ts`, as slug, latitude and longitude, in a generated source file in the Venu folder, available to the background job. Towns abroad are not included: abroad every set counts at sea level, so coordinates give the same rules with a better position.
- **The generator:** a script in `tools/` (like the Hebcal fixture scripts) reads FamCal's `src/site/cities.ts` from the folder beside this repo (`../famcalbot`), read-only, and writes that file. It fails loudly when a row can't be read, and prints the count. It is re-run by hand when FamCal adds towns; the generated file is committed.
- **Choosing:** the nearest listed town whose point is within 3 km of the watch's position (3 km is how far FamCal's own grid reaches from a town's point). Found: ask by `city=<slug>`. None within 3 km, or outside Israel: ask by coordinates (the API's point rule).
- **Known edges:** a big town (Jerusalem) has parts farther than 3 km from its point; there the watch asks by coordinates. In an unlisted village near a listed town, the watch uses the point rule. The bot centres its grid on the place name the user typed, and the town list centres on GeoNames' point, so their heights can differ by a few metres in rare cases.

### Fetching (background job, Venu only)

- **Request:** `GET https://zehayom.app/api/v1/day?city=<slug>&date=yyyy-MM-dd&community=sephardi` in a listed town, otherwise `…/day?lat=…&lon=…&date=…&community=sephardi`. The header is `Authorization: Bearer <key>`, JSON response. `lang` is left out: the names are the watch's own, and the default English answer is smaller. No other parameter is sent.
- **Address (the user's call, 2026-12-17: "also you can move to zehayom.app"):** the base address is one constant in the code, `https://zehayom.app/api/v1/`.
  - FamCal is now ZeHayom (`famcalbot/docs/superpowers/specs/2026-12-16-rebrand-zehayom-design.md`; API reference `docs/api/jewish-times-v1.md`). The API and its keys are unchanged; `famcal.bot/api/v1/*` stays served, without a redirect, for at least 180 days, so a watch with an older build keeps working.
  - After the move, the constant changes in one line and the user copies the new `.prg` to the watch. A sideloaded app never updates itself, and moving the address to the private file would not avoid that rebuild.
- **Position:** the last known position the app stored (`Storage` key `loc`, written by the screen and the glance; `SunTimes.location()`), with lat/lon to 4 decimals. It picks the town or the point as above. With no stored position there is no request (logged): Jerusalem's times would mislead someone elsewhere.
- **Days kept:** today through 6 days ahead, fetched today first, then tomorrow, then the rest. Yesterday's list is kept until its midnight row has passed. Older days are dropped.
- **Per run:** the job first does the parasha fetch when that is due (unchanged), then up to 3 day requests one after another, storing each day as it arrives, then exits once. A week fills over a few hourly runs; today and tomorrow come first. No request starts once 20 s of the job have passed, leaving 10 s for the last answer before Garmin's 30 s limit; the rest waits for the next run. An answer slower than that is still cut off, and the days already stored stay.
- **When:**
  - On every run of the existing hourly background job.
  - Right away when the app opens and today's or tomorrow's list for here is missing (a one-off event, the same as the parasha's first fetch). So with the phone nearby, the list appears a few seconds after the first opening.
- **Validity:** each stored day remembers the place it was asked for: a town slug (with the town's point) or a point.
  - A town day matches while the watch's choice is still that town. A point day matches while the position is within 2 km of the point and no listed town is chosen. Otherwise the days are fetched again (today and tomorrow first).
  - Until the new ones arrive, the old list is still shown within 10 km of its town's point or its point (an error of about a minute at most on flat ground). Beyond 10 km the screen falls back to sunrise and sunset.
  - FamCal's answer never changes for the same inputs, so a matching day is never fetched again.
- **What is stored:** per day, the civil date, the place it was fetched for (town slug, or lat/lon), and per row the key, the instant (`at`, as Unix seconds) and the local time (seconds since midnight). Nothing else from the answer is kept; it is compacted inside the callback, as the Hebcal answer is. Each Storage value stays under 8 KB.
- **The one-off event must survive:** today the glance's own schedule call (`Parasha.scheduleSync`) replaces any registered one-off event with the hourly one once the parasha cache exists. The zmanim one-off must not be cancelled that way, by the glance or by the end of another background run: a one-off that has not fired yet (set after the last background run started, at most 5 minutes overdue) is kept; once it has fired, the hourly event returns. Each run stores its own start time, since the platform's record of the last event reads empty after any app start.
- **Errors:** every outcome is logged in the app's log, like the Hebcal fetch: `famcal <status> <code> mem <used>/<total>`, with FamCal's error `code` when there is one. Any failure (401 `INVALID_KEY`, 429, 503, a Bluetooth error, out of memory) stops this run's chain. The next hourly run tries again. No key configured: logged, no request.
- **The parasha fetch:** it must behave exactly as today, on both watches and in the face, which uses the same service.

### The key (the repo is public)

- The user makes a key in FamCal's admin panel (API keys › New key), named "Garmin", with no web origins.
- It lives in a gitignored `glance/resources-private/properties.xml` as an app property, built into the Venu app only. A committed `glance/resources-private.example/properties.xml` holds an empty value, and the README's Build section says to copy it.
- The background job reads it with `Application.Properties.getValue`. A missing or empty key means no request, logged, and the screen falls back.
- The key never appears in a log, a test, a commit or the README. It is inside the built `.prg`, which is already gitignored and is sideloaded only.

### Venu only, for now

- All new code goes in the Venu folders (`glance/source-round`, `glance/resources-round`, a new `glance/test-round`).
- The Instinct build keeps today's behaviour. The only shared-code changes are a tiny service hook and a per-watch input hook, with empty Instinct versions so the shared `HebrewDateApp` still compiles.
- The glance itself (the small view in the glance list) and the watch faces are unchanged.

## Goals

- The Venu app shows the day's zmanim, FamCal's Sephardi set, with the next one marked, and works offline for a week.
- In a listed Israeli town, the times are the bot's and the Mini App's to the minute.
- No change to the parasha, the glance, the faces or the Instinct.

## Non-goals

- The Instinct (later, on the same fetch).
- Choosing the community or another place on the watch: always Sephardi, always here.
- Other days' lists (paging by day), the halachic hour line, FamCal's holidays or Hebrew date (the app keeps its own).
- **FamCal's credits text** (Copernicus terrain data, GeoNames, OpenStreetMap). The API docs ask apps to show it wherever the times show. A 390 px watch has no room for 400 characters, and this is a personal sideloaded build, so the watch doesn't show it. The user can rule otherwise.

## Anti-goals

- A list that disagrees with FamCal: with the bot and the Mini App in a listed town, with FamCal's API for the same point elsewhere.
- A blank or broken screen when the phone, the key or the data is missing.
- The key in the public repo.

## Testing

- Unit tests (simulator, no network; FamCal is mocked with Dictionaries shaped like its answers, using public values only):
  - compacting a weekday, a Friday (candle lighting), a Shabbat (end row) and a summer day (midnight row at 00:xx);
  - null times, an unknown key and an error body;
  - choosing the day and the next row across midnight;
  - choosing the town: inside 3 km, just outside, between two towns (nearest wins), abroad (point);
  - the 2 km and 10 km rules, for town days and point days;
  - dropping old days, and the 8 KB value limit.
- Render tests at 390 px: every name fits its row at some allowed size, in regular and bold. Screens are drawn with a list, with no list (fallback) and scrolled to the end.
- The parasha tests and both watches' suites pass unchanged.
- The generated town list: 51 rows, `harish` among them, each point to 4 decimals.
- **One live check before the watch:** the simulator runs the real background job against `zehayom.app` with the user's key (a handful of GETs, one by town and one by point), to prove the header, the answer and the memory figure. The user's approval of this spec covers those requests.
- Then on the watch: the list, swipes, Back, and the log lines.

## Left to the builder

- The exact Storage layout (one value per day or one array), within the 8 KB limit.
- How the service hook and the input hook are named and split between the shared and Venu folders, provided the Instinct and the face behave as today.
- The redraw timer's mechanics.
