# App Store images

The screenshots, the header and the search results image of the App Store page are built here.

    python3 Store/build.py

The images land in `Store/out/`, which is not committed. Building needs Google Chrome and
the Pillow package (`pip3 install pillow`).

| Image | Size | Where it goes in App Store Connect |
| --- | --- | --- |
| `iphone-*.png` | 1320 × 2868 | App Previews and Screenshots, iPhone |
| `ipad-*.png` | 2064 × 2752 | App Previews and Screenshots, iPad 13" |
| `duo-*.png` | 2007 × 2853 | App Previews and Screenshots, iPhone Duo |
| `header.png` | 3840 × 1646 | Header and Search Results, Header |
| `search.png` | 3840 × 2560 | Header and Search Results, Search Results |

`header-debug.png` and `search-debug.png` show Apple's safe area as a dashed frame:
what matters must stay inside it, the rest may be cropped.

## What the images are made of

- `captures/` holds the app's own screens, taken in the simulator in English.
  When the interface changes, replace them with new captures of the same size
  (see below for the live screen).
- `scene.svg` is a drawing of a baby asleep in a cot. The simulator has no camera, so the
  live screen shows no picture there: `composite.py` puts the drawing behind the screen's
  real controls. A capture from two real devices would be better, and would replace both.
- The captions, their order and the layouts are at the top of `build.py`.

## Retaking the live screen

`live.png` and `commands.png` need a parent unit linked to a baby unit. The two-device
test makes that session and keeps a picture of both moments: `parent-quiet` (every
command off) becomes `live.png`, and `parent-commands` becomes `commands.png`. Run it in
English on a simulator of the right size, an iPhone Pro Max for `phone/` and a 13-inch
iPad for `pad/`, after `Scripts/test-simulators.sh` has built the app:

    derived=DerivedData/simulators
    app=$derived/Build/Products/Debug-iphonesimulator/Babyphone.app
    Scripts/start-simulator.sh <parent simulator> $app
    xcrun simctl status_bar <parent simulator> override --time 09:41 --batteryState charging --batteryLevel 100
    Scripts/start-baby-unit.sh <another iPhone simulator, booted> $app /tmp/session
    TEST_RUNNER_NUZZLECAM_SHARED_DIR=/tmp/session TEST_RUNNER_NUZZLECAM_UI_LANGUAGE=en \
      xcodebuild test-without-building -project Babyphone.xcodeproj -scheme BabyphoneUITests \
      -destination "id=<parent simulator>" -derivedDataPath $derived \
      -only-testing:BabyphoneUITests/TwoDeviceTests -resultBundlePath Captures.xcresult
    xcrun xcresulttool export attachments --path Captures.xcresult --output-path Captures

`Captures/manifest.json` says which file is which picture. `composite.py` finds the lit
"picture off" button by itself, wherever it sits on the rail.
