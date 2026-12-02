# Alan's Tool

**Geotag your photos with a GPX track.** Alan's Tool is a macOS app that writes GPS coordinates into many photos at once, using the position recorded in a GPX file at the moment each photo was taken.

Went hiking, running or cycling with a GPS watch while shooting with a camera that has no GPS? Drop in the photos and the track, check the preview on the map, and click Apply.

![Alan's Tool: photos on the left, GPX track and tagged positions on the map on the right](docs/screenshot.png)

## Download

**[Download the latest version](https://github.com/ttan/alans-tool/releases/latest)** (DMG, for Apple silicon and Intel Macs).

Open the DMG and drag **Alan's Tool** to your Applications folder. The app is signed and notarized by Apple.

Requires macOS 14 (Sonoma) or later.

## How to use it

1. **Add photos.** Drop photos or folders onto the photos box, or click **Choose…**. Turn on **Include subfolders** to scan nested folders.
2. **Add a GPX track.** Drop one or more `.gpx` files onto the track box, or click **Choose…**. You can combine several files, tracks and segments.
3. **Check the preview.** The table lists every photo with its capture time, what will happen to it and the position it will get. The map shows:
   - the GPX track in **blue**
   - new positions in **green**
   - positions already stored in photos in **orange**

   Select a row to zoom to that photo on the map.
4. **Click Apply.** The positions are written into the files, in place. If some photos already have a location, the app asks whether to replace it or keep it.

The bar at the bottom sums up how many photos will be tagged, how many already have a location and how many are off the track.

### Removing location data

Add photos without a GPX file: the app shows which photos contain location data and offers **Remove Location Data…** to delete it, for instance before sharing them.

## Supported files

- **Photos:** JPEG, HEIC/HEIF, PNG, TIFF, WebP, AVIF, JPEG XL
- **RAW:** DNG, CR2, CR3, NEF, ARW, RAF, ORF, RW2, PEF, SRW and more
- **Tracks:** GPX, from any GPS watch, bike computer or app (Garmin, Coros, Suunto, Strava, Komoot, …)

Videos are ignored.

## How photos are matched

- Each photo snaps to the **nearest track point in time**.
- A photo is tagged only if that point is within the **Max gap** (10 minutes by default). Otherwise it is listed as *Off track*. Raise the gap if you paused the recording, lower it to be stricter.
- **Camera time zone.** Cameras record local time without a time zone, while GPX files use UTC. The app detects the camera's time zone automatically, by picking the offset under which the most photos fall on the track. You can change it by hand; **Auto-detect** brings back the automatic choice.
- **Use time zone saved in photos.** Phones and many recent cameras save their UTC offset in each photo. When this option is on, the app uses it instead of the camera time zone.
- **Altitude** is written too, when the GPX file has elevation.

> **Tip:** if your camera's clock was off, set the correct time zone or check the preview before applying: photos that land far from where you expect are a sign the clock was wrong.

## What gets written

The standard EXIF GPS tags (latitude, longitude, altitude, GPS date and time), directly in the file, RAW files included. Apple Photos, Lightroom, Capture One, Finder and online services all read this location. Existing XMP location tags are updated with the same values. The file's modification date is kept.

> **Lightroom Classic:** if a RAW file already has an `.xmp` sidecar, Lightroom keeps using its own catalog data. Select the photos and use *Metadata → Read Metadata from File* after tagging.

Files are changed in place: keep a backup of photos you can't afford to lose.

## Credits

Metadata is read and written with [ExifTool](https://exiftool.org) by Phil Harvey, bundled with the app and distributed under the same terms as Perl (Artistic License / GPL). The license texts are in *Alan's Tool › About Alan's Tool*.
