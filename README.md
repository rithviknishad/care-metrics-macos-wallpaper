# Care Live Wallpaper

![Care Live Wallpaper in dark mode: the pixel Care mark glowing at the centre of a green pixel grid, an ECG trace running through it, and below it a running count of patient care recorded with five smaller figures](docs/screenshot-dark.jpg)

An animated macOS desktop built from the Care pixel mark: the heart-plus beats over a glowing pixel grid. Each beat glows through the gaps in the mark, then rolls out across the grid as a ripple in the outline of the mark itself (its two lobes, the notch, the stepped rows down to the point) with softened corners. A pixel ECG trace sweeps through the plus's cross-bar. Small plus signs and Care marks blink in and out across the grid. Below the mark, a running count of patient care recorded on Care ticks up live, with the Care metrics dashboard's other highlights underneath. All numbers come from the public data behind [metrics.ohc.network](https://metrics.ohc.network).

- **`web/index.html`**: the scene, a self-contained WebGL2 page, so it also works in a browser or in wallpaper apps such as Plash.
- **`web/pace.js`**: the live estimate behind the count, ported from the dashboard (`src/lib/pace.ts` in `ohcnetwork/care_metrics`).
- **`macos/`**: a small AppKit host that shows the page behind the desktop icons on every display, with a menu bar item.
- **`tizen/`**: a Samsung TV (Tizen) app that runs the same scene full screen. See [Samsung TV](#samsung-tv).

| Light mode | Close-up |
| --- | --- |
| ![The same scene in light mode: a pale green grid with the Care mark in deeper greens, and the last digit of the count glowing as it ticks over](docs/screenshot-light.jpg) | ![Close-up of the Care mark with the grid glowing through its gaps, the "Patient care recorded" count, and the row of smaller figures: patients registered, how often a patient receives care, how often a home health visit is recorded, facilities and users, and people in regions served](docs/closeup.jpg) |

<sub>Captured on a 6K display on 1 Dec 2026. The numbers are live, so yours will differ.</sub>

## Install

Download the latest `Care-Live-Wallpaper-v….zip` from [Releases](https://github.com/rithviknishad/care-metrics-macos-wallpaper/releases/latest), open it, and drag **Care Live Wallpaper** into Applications. It needs macOS 14 or later, on Apple silicon or Intel.

Releases aren't notarized by Apple yet, so macOS blocks the app the first time you open it: go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

Each release lists the zip's SHA-256 and carries a build-provenance attestation, so you can check it was built by this repository's workflow from that tag:

```bash
gh attestation verify Care-Live-Wallpaper-v1.0.0.zip -R rithviknishad/care-metrics-macos-wallpaper
```

## Build and run

Needs macOS 14 or later and the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/rithviknishad/care-metrics-macos-wallpaper.git
```

```bash
cd care-metrics-macos-wallpaper && ./build.sh
```

```bash
open "build/Care Live Wallpaper.app"
```

To keep it, drag `build/Care Live Wallpaper.app` into `/Applications`, then turn on **Open at Login** from its menu bar icon.

## Menu bar options

| Menu | Choices |
| --- | --- |
| Animation | Always (default), Only on Power Adapter (holds a still frame on battery and starts again when you plug in), Never |
| Heart Rate | Sleeping 40 · Calm 46 (default) · Resting 56 · Active 72 bpm |
| Mark Size | Small, Medium (default, about 1/6 of the screen height), Large |
| Effects | ECG trace, heartbeat ripples, ambient pixels, cursor glow, Care metrics |
| Appearance | Match System, Dark, Light |
| Pixel Grid | Fine (5 grid pixels per mark pixel), Classic (3, chunkier) |
| Frame Rate | Auto (60 fps on power, 30 fps on battery or in Low Power Mode), 60, 30 |

**Open Care Metrics Dashboard** opens [metrics.ohc.network](https://metrics.ohc.network), and the menu shows the date of the data being displayed.

## Care metrics readout

The readout is set in Figtree, the Care UI typeface; `web/fonts` bundles it under the SIL Open Font License. It is styled like the vitals on a patient monitor, with no box behind it. The grid stays intact, but its glow, sparkles and ripples go quiet under the text so it reads cleanly. Nothing rotates: everything stays in place.

**Patient care recorded** is the running number, the same live estimate as the counter at the top of [metrics.ohc.network](https://metrics.ohc.network):

- Each deployment's last nightly count of encounters, plus its average daily increase over the last 7 complete days, projected forward from when that count was taken (for at most 36 hours).
- The projection follows the time of day in IST: about 1.8x the daily average between 7 am and 7 pm, about 0.2x at night, adding up to the same daily total.
- Retired deployments' final counts are included, as on the dashboard.
- The count grows like real arrivals: one at a time (now and then two), at random gaps that match the current rate. It is steered to stay close to the estimate and never counts down.
- Changed digits roll up into place and glow briefly, and each new encounter lights a small plus somewhere on the grid.
- On first show it counts up from the last real count to the current estimate.

Under it, the dashboard's other highlights are shown as small figures:

| Figure | Example | From |
| --- | --- | --- |
| Patients registered | 18,90,380 | Every deployment's latest `patients`, retired ones included |
| Every 9 s, a patient receives care | 9 s | 1 day ÷ the 7-day average of new encounters per day, summed across deployments |
| Every 11 s, a home health visit | 11 s | The same, for the busiest encounter class (`care_encounters_by_type`) |
| Facilities · users | 3,456 · 20,329 | Every deployment's latest `facilities` and `users` |
| People in regions served | 19.3 crore | Projected 2026 population of the states with a state-wide Care deployment (`coverage.json` in the dashboard repo, copied into `pace.js`) |

(Examples are from 1 Dec 2026; they matched the dashboard exactly.) Numbers follow the system's locale, as the dashboard does: 18,90,380 and crore with Indian grouping, 1,890,380 and million otherwise. The bottom-right corner says the count is a live estimate and shows when the data was last counted, as an ISO 8601 timestamp (`generated_at` in `index.json`), next to a small LED that beats with the heart.

The macOS app downloads [`data/index.json`](https://metrics.ohc.network/data/index.json) and each live deployment's `data/<id>/history.json` (now, then hourly, revalidating with ETags), trims the histories to the last 16 days and the series the page uses, caches the result for offline starts, and hands it to the page. Served over http(s) outside the app, the page fetches the same files itself. To feed it by hand, call `careWallpaper.metrics({ index, histories })`, or hide the readout with `metrics=0`.

Rendering stops while a display is asleep or its desktop is completely covered, for example by a full-screen app. When *Reduce motion* is on in Accessibility settings, the ripples and the ECG trace are turned off and the beat is softened.

## Samsung TV

`tizen/` packages the scene as a Samsung TV app. It opens from the TV's Apps list as **Care Live Wallpaper** and runs full screen, with no Mac needed:

- It fetches the Care metrics itself (now, then hourly) and keeps the last numbers for offline starts.
- It keeps the TV's screen saver off while it's open, and pauses when another app or input is in front.
- The remote's Back button closes it.
- It always uses the dark theme, with the metrics text 1.5 times larger so it reads across a room.

On a 2025 Crystal UHD (Tizen 9.0, Mali-G52 GPU) it runs at about 30 fps. TV web apps draw at 1920×1080, and the TV scales that up to 4K. There's no wallpaper or Ambient Mode on Crystal UHD models, so this is an app you leave open.

### One-time setup

1. Install the [Tizen Studio](https://developer.tizen.org/development/tizen-studio/download) CLI into `~/tizen-studio`. Apple silicon Macs also need Rosetta 2, because Tizen Studio is Intel-only. Then add **Samsung Certificate Extension** and **Certificate Manager** from its package manager.
2. Turn on Developer Mode on the TV: open **Apps**, open **App Settings**, type `1 2 3 4 5` on the remote, switch **Developer mode** on, and enter the Mac's IP address. Then fully restart the TV: hold the remote's power button until it reboots.
3. Connect: `~/tizen-studio/tools/sdb connect <TV IP address>`. If it can't connect, start the bridge first with `~/tizen-studio/tools/sdb start-server`.
4. In Certificate Manager, create a **Samsung** › **TV** certificate profile with a distributor certificate for the connected TV. It signs in with a Samsung account.

### Build and install

```bash
./tizen/build.sh --install <TV IP address>
```

This builds `build/tizen/CareLiveWallpaper.wgt` from `web/` plus `tizen/` (`config.xml`, `tv.js` and the icon). It signs it with Certificate Manager's active profile, or `CERT_PROFILE`, then installs and opens it. Without `--install` it only builds the package. The certificate covers only the TVs listed in it, so add a TV's ID in Certificate Manager before installing on another TV. Release builds don't include the TV app, because it has to be signed with your own Samsung certificate.

## Using the scene elsewhere

Serve `web/` (for example `python3 -m http.server --directory web`) and open it in a browser, or point any web-wallpaper app at it. Opened straight from disk, it runs without the metrics. URL parameters override the defaults:

```
index.html?bpm=64&theme=light&density=3&ecg=0&reassemble=0
```

`bpm` (default 46), `ecg`, `ripple`, `ambient`, `cursor`, `metrics`, `theme` (`system`/`dark`/`light`), `density` (`5`/`3`), `fps`, `size` (scale of the mark and grid), `text` (size of the metrics text, relative to the mark), `reassemble` (seconds between the mark breaking apart and snapping back together; `0` = never).

## Matching still image

The lock screen and Mission Control show the system wallpaper, not this app. To make them match, export a frame and set it as your desktop picture in System Settings:

```bash
"build/Care Live Wallpaper.app/Contents/MacOS/CareLiveWallpaper" --snapshot 6 ~/Desktop/care-wallpaper.png
```

It renders for 6 seconds, saves the frame at your display's full resolution, and quits.

While editing the scene, `--web <dir>` loads the page from a working copy instead of the copy bundled in the app.

## Releasing

Every push to `main` and every pull request builds the app on GitHub Actions ([`.github/workflows/build.yml`](.github/workflows/build.yml)), and the zip is attached to the run for 30 days. To publish a release, push a version tag:

```bash
git tag v1.0.1
```

```bash
git push origin v1.0.1
```

The workflow then:

1. Builds a universal app stamped with that version.
2. Zips it and attests its build provenance.
3. Publishes a GitHub Release with the zip, its SHA-256, install notes, and the changes since the last release.

A tag with a suffix, such as `v1.1.0-beta.1`, becomes a pre-release.

To sign releases with a Developer ID and have Apple notarize them, add these repository secrets. That removes the Open Anyway step. All six are needed; until then, builds are ad-hoc signed.

| Secret | What it holds |
| --- | --- |
| `MACOS_CERTIFICATE` | Developer ID Application certificate and private key, as a base64-encoded `.p12` |
| `MACOS_CERTIFICATE_PASSWORD` | The `.p12`'s password |
| `MACOS_SIGNING_IDENTITY` | For example `Developer ID Application: Your Name (TEAMID)` |
| `NOTARY_API_KEY` | An App Store Connect API key, as a base64-encoded `.p8` |
| `NOTARY_KEY_ID` | That key's ID |
| `NOTARY_ISSUER` | The issuer ID shown with it |

`build.sh` takes the same settings locally: `VERSION`, `BUILD_NUMBER`, `SIGN_IDENTITY` and `REQUIRE_UNIVERSAL` (see the top of the script).

## License

The code is under the [MIT License](LICENSE). Figtree, in `web/fonts`, is under the SIL Open Font License 1.1 (`web/fonts/Figtree-OFL.txt`). The Care name and pixel mark are Open Healthcare Network's brand ([ohcnetwork/branding](https://github.com/ohcnetwork/branding)) and are not covered by the MIT License.
