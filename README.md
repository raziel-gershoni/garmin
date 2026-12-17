# Hebrew Face for Garmin Instinct 3 and Venu 4

Two Connect IQ apps for the Instinct 3 (Tactical) Solar (`instinct3solar45mm`) and the Venu 4 41 mm (`venu441mm`). Unless a section says Venu, the text below describes the Instinct:

- **Hebrew Face** (`face/`): a watch face.
  ```
   ב׳ 19.10          (steps gauge) ← slot 3 in the round window
   ♥ 80  ▭ 5d        ← slots 1–2
   ▲ -17m            ← slot 4
   ░░░░░░░░░░░░░░░░░
   ░░░░ 8:05:24 ░░░░ ← grey band with the seven-segment time and seconds
   ░░░░░░░░░░░░░░░░░
     ח׳ חשון תשפ״ז    ← full Hebrew date
      פרשת לך־לך      ← or the holiday when that Shabbat has none
   ☀ 06:44  ☀ 18:03  ← slots 5–6
  ```
  - Gregorian date in Hebrew (weekday letter, day.month) beside the round window, which shows slot 3 with an arc for gauges: battery, Body Battery, stress and sleep score fill out of 100; steps, floors and this week's intensity minutes against the watch's goals; Sunrise/sunset over the day or night so far.
  - The time sits on a grey band, like the native faces' time band. It follows the watch's 12/24-hour setting and never shifts sideways; the seconds keep ticking in low power unless the watch finds that over its power budget.
  - Full Hebrew date and the week's parasha under the band; long dates and titles step down a font size, and nothing is abbreviated.
  - Six swappable data slots. Widgets: heart rate, battery, steps, altitude, sunrise, sunset, Body Battery, solar, notifications, calories, stress, floors climbed, intensity minutes, temperature, high/low temperature, pulse ox, respiration, sleep score, pressure, recovery time, VO2 max, next calendar event, weekly run distance, and "Sunrise/sunset" (the next of the two).
  - The Instinct's on-watch settings show a list of widgets for each slot.
  - **Venu 4 (41 mm):** an analog dial with a different look, built from the same project.
    - The full Hebrew date curves along the top rim and the parasha or holiday along the bottom rim; the Gregorian date ("ב׳ 19.10") sits under 12.
    - Its widgets are picked in the watch's own face editor (Watch Face → Hebrew Face → Data), not in a settings menu; checked on the watch. A choice is kept only once it is confirmed in the editor; leaving without confirming drops it. It has five spots (no Solar widget, no light theme): four subdials with Material Design icons, 1 top-left, 2 top-right, 3 bottom-left, 4 bottom-right, and spot 5, the ring above 6. Gauges get a ring in the bottom row and in spot 5, filling as on the Instinct (battery, Body Battery, stress and sleep score out of 100; steps, floors and this week's intensity minutes against the watch's goals; the sun ring over the day or night so far). The watch has no combined "Sunrise/sunset" data: picking Sunrise or Sunset in any spot gives it, the next of the two.
    - See-through capsule hands (a short thick hour hand, a long thin minute hand) so the data shows through them, and, while the watch is awake, the current second's tick lit orange.
    - A barely visible dark grey hour hand under the data shows where the hour hand would be in the other season: on summer time through the winter, on winter time through the summer.
    - The always-on view is dim, with grey hands, and shifts a few pixels each minute against burn-in.
    - Touch-and-hold on a ring opens the matching native Garmin view (heart rate, steps, battery, sunrise/sunset and so on); checked on the watch.
- **Hebrew Date** (`glance/`): a glance with the Hebrew date and parasha, for use with any watch face. Opening it shows both dates, the parasha, sunrise and sunset, laid out like the face. On the Venu the detail view is round, with the dates on the rim and the Gregorian date under 12. The middle lists the day's zmanim from ZeHayom, formerly FamCal (Sephardi), five rows at a time: swipe up and down to scroll. The next zman is bold (white, or orange for candle lighting and the end of Shabbat or Yom Tov, which are always orange until they pass); past ones are dim. Without a stored list (no key, no phone yet, or far from it) it shows sunrise and sunset instead.

How it works:
- **Hebrew date:** calculated on the watch, so it works offline. It changes at sunset, using the watch's own sunset when available. Otherwise it calculates sunset from the last known GPS position, or Jerusalem if there's none.
- **Parasha and holidays:** come from [Hebcal](https://www.hebcal.com) on the Israel schedule. They are fetched at most once a day through the phone and cached about six weeks ahead.
- **Zmanim (Venu):** come from ZeHayom's API (`https://zehayom.app/api/v1/day`) through the phone, in the same hourly background job, up to three days a run, and a week is kept on the watch. Within 3 km of one of ZeHayom's Israeli towns the watch asks by town, so the times match ZeHayom's bot (the town's highest point); elsewhere it asks by position. Opening the app with today's or tomorrow's list missing fetches them a few seconds later. Design: `docs/superpowers/specs/2026-12-16-venu-zmanim-design.md`.

Design: `docs/superpowers/specs/2026-10-18-hebrew-face-design.md`.

## Install on the watch (sideload)

1. Build, or take the `.prg` files from a build: `face/bin/HebrewFace.prg`, `glance/bin/HebrewDate.prg` (Venu: `HebrewFace-venu.prg`, `HebrewDate-venu.prg`).
2. Instinct: on the watch, hold **MENU** › System › USB Mode › **MTP**.
3. Quit Garmin Express if it's running, then connect the watch by USB and open **OpenMTP**.
4. Copy both `.prg` files into `/GARMIN/APPS/` on the watch, then unplug.
5. Instinct: select the face with hold **MENU** › Watch Face › **Hebrew Face** › Apply.
6. Instinct: add the glance with hold **MENU** › Appearance › Glances › Add › **Hebrew Date**.
7. Instinct: settings (slots, dark/light): hold **MENU** › Watch Face, then choose Hebrew Face's settings entry.

Venu 4: copy `HebrewFace-venu.prg` and `HebrewDate-venu.prg` the same way (steps 3-4), then choose the face from the watch-face list on the watch. Its widgets are picked in the watch's own editor (Watch Face → Hebrew Face → Data; not yet confirmed on the watch for a sideloaded face); dark/light is Instinct-only.

The parasha line fills in after the first background sync, which runs right after the face first starts with the phone connected (retries are hourly). To read logs, create an empty `/GARMIN/APPS/LOGS/HEBREWFACE.TXT` (or `HEBREWDATE.TXT`); crashes go to `/GARMIN/APPS/LOGS/CIQ_LOG.YAML`.

## Build

Requires the Connect IQ SDK 9.2+ (via the SDK Manager), JDK 17 and a developer key.

```sh
cd face   # or glance
# Instinct
monkeyc -d instinct3solar45mm -f monkey.jungle -o bin/HebrewFace.prg -y ~/.connectiq/developer_key.der -r
# Venu 4 (41 mm)
monkeyc -d venu441mm -f monkey.jungle -o bin/HebrewFace-venu.prg -y ~/.connectiq/developer_key.der -r
```

In `glance/` the outputs are `bin/HebrewDate.prg` and `bin/HebrewDate-venu.prg`. `-r` makes the small release build.

Zmanim on the Venu need a ZeHayom API key (admin panel, API keys, New key): copy `glance/resources-private.example/` to `glance/resources-private/` and put the key in `properties.xml`. That folder is gitignored; without it the app builds and shows sunrise and sunset.

## Tests

```sh
connectiq &   # start the simulator
cd face       # or glance
DEVICE=instinct3solar45mm   # or venu441mm
monkeyc -d $DEVICE -f monkey.jungle -o bin/test-$DEVICE.prg -y ~/.connectiq/developer_key.der -t
monkeydo bin/test-$DEVICE.prg $DEVICE -t
```

Run the suite on both devices (`instinct3solar45mm` and `venu441mm`), for `face/` and `glance/`.

The test fixtures come from `@hebcal/core` (`cd tools && npm install`):

- `node hebcal-oracle.mjs` checks a line-by-line JS copy of the calendar code against Hebcal for every day from 1900 to 2100, then writes the date fixtures.
- `node sun-oracle.mjs` writes the sunrise/sunset fixtures.
- `node titles-oracle.mjs` writes the parasha/holiday title fixtures used by the layout tests.
- `python3 tools/make_assets.py` regenerates the icon font, the seven-segment time font, launcher icons and the band's dither bitmap.
- `node build-icons.mjs` (in `tools/`) regenerates the Venu icons from Material Design Icons (licence in `tools/LICENSE-mdi.txt`).
- `node famcal-towns.mjs` regenerates the Venu's town list from ZeHayom's `src/site/cities.ts` (read-only, in the `famcalbot` repo), when it adds towns.
