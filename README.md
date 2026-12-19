# Photo Shuffle

An iPhone app whose main feature is a Home Screen widget that shuffles through your photos and lets you sort each one from the widget: Next, Delete, Favourite, Add to album, Share, Undo. "Delete" only moves the photo to a **To delete** album; you clear that album in the app with one iOS confirmation.

Built with SwiftUI, WidgetKit, App Intents and PhotoKit. Needs **iOS 17 or later**. Runs on iPhone and iPad. Written without a Mac, so it has **never been compiled**. Expect a few small compile errors on the first build; they should be quick fixes (paste the error into Claude).

## What's in the folder

| Path | What it is |
|---|---|
| `PhotoShuffle.xcodeproj` | Open this in Xcode |
| `Shared/` | Code used by both the app and the widget: shared folder (App Group), shuffled list, thumbnails, PhotoKit helpers, the button actions (App Intents) |
| `App/` | The app: welcome and photo access, shuffle range, To delete review, photo and share screen, widget tips |
| `Widget/` | The widgets: **Photo Shuffle** (small, medium, large) and **Test: add to album** (build step 1) |
| `tools/generate_xcodeproj.rb` | Rebuilds the `.xcodeproj` if it ever gets broken (`gem install xcodeproj`, then `ruby tools/generate_xcodeproj.rb .`) |

## No Mac? Use TestFlight

See **[SETUP-TESTFLIGHT.md](SETUP-TESTFLIGHT.md)**. GitHub builds the app on a cloud Mac and sends it to TestFlight, and you install it on your iPhone or iPad. Every push to `main` also runs a compile check.

## Build and run on your iPhone from a rented Mac

You need: a Mac with **Xcode 16 or newer** (free from the Mac App Store; most rented Macs have it), your iPhone and a USB cable, and an Apple ID. A rented cloud Mac can't see a USB cable, so for those see "Cloud Mac" below.

1. **Copy the folder to the Mac** (download the zip, or AirDrop it) and double-click `PhotoShuffle.xcodeproj`.
2. **Set your bundle ID once.** Click the blue **PhotoShuffle** project at the top of the left sidebar, select the **project** (not a target) under PROJECT, open **Build Settings**, search for `BUNDLE_ID_PREFIX` and change `com.example` to something unique like `com.yourname`. The app ID, widget ID and App Group all follow from it.
3. **Sign both targets.** Select the **PhotoShuffle** target, open **Signing & Capabilities**, tick *Automatically manage signing* and pick your Team (add your Apple ID under Xcode > Settings > Accounts if none is listed). Do the same for the **PhotoShuffleWidget** target.
4. **Check the App Group.** Still in Signing & Capabilities, each target should show an *App Groups* section with `group.com.yourname.photoshuffle`. If it has a red warning, click the refresh button or tick the group. If there's no App Groups section, click **+ Capability**, add **App Groups**, then add exactly that group (same on both targets).
5. **Prepare the iPhone.** Plug it in and tap *Trust*. Turn on **Settings > Privacy & Security > Developer Mode** and restart when asked.
6. **Run.** Pick your iPhone in the device menu at the top of Xcode and press ▶︎ (Cmd+R). The first time, the iPhone may block it: go to **Settings > General > VPN & Device Management**, tap your Apple ID and trust it, then run again.
7. **In the app**, tap *Allow access to Photos* and choose **Allow Full Access**, then pick a range and tap *Start shuffle*.

**Free Apple ID vs paid membership.** With a free Apple ID the app expires after 7 days and you re-run it from Xcode. Free accounts have limits on capabilities; if Xcode refuses the App Groups capability with your free team, you'll need the Apple Developer Program ($99/year), which you'd want anyway for TestFlight.

**Cloud Mac** (MacinCloud, AWS and so on): you can open, sign and build the project there, but you can't plug in a phone. With a paid membership, use **Product > Archive**, then **Distribute App > TestFlight**, and install from the TestFlight app on your iPhone.

## First thing to test: can the widget change photos on its own?

This is the plan's risk 1 and build step 1.

1. After running the app once and allowing full access, go to the Home Screen, hold an empty spot, tap **Edit > Add Widget**, search **Photo Shuffle** and add **Test: add to album** (small).
2. Tap **Add to test album** on the widget.
3. Read the line on the widget (also shown in the app's Shuffle tab under *Widget test result*):
   - `✅ Added at 10:42 (ran in widget)` means the widget made the change itself. The whole design works as planned.
   - `✅ ... (ran in app)` means iOS ran it through the app in the background. Still fine for users.
   - `❌ ...` means it failed. The fallback is to save actions in the shared folder and apply them when the app opens.
4. Open Apple's Photos app and check that the photo is in the **Shuffle test** album.
5. Note whether iOS showed any permission pop-up (risk 3). Then try Favourite and Delete on the main widget the same way.

Once it's proven you can remove the test widget from `Widget/PhotoShuffleWidgetBundle.swift`.

## What's built (first version)

- **Shuffle range**: all photos, last month, this year, custom dates, one album, on this day, screenshots only.
- **Shuffled list** of photo IDs saved in the App Group. The widget moves a pointer along it, so nothing repeats until the list runs out, then it reshuffles.
- **Thumbnails** about 600 px, saved in the App Group; the widget only loads these (widgets have about 30 MB of memory). The app downloads small copies of iCloud photos ahead of time; the widget never downloads, and falls back to the phone's own small preview.
- **Widget sizes**: Small (photo with 2 corner buttons), Medium (photo left, 4 buttons right), Large (photo on top, 6 buttons below).
- **Edit Widget settings**: what each of the 6 button slots does, either an action or "add to" any of your albums. Each widget has its own settings.
- **Actions**: tap the photo for Next; Delete (to the To delete album); Favourite (toggles); Add to album (toggles); Undo (last 30 steps); Share (opens the app with the share sheet); Open Photos; Open app.
- **To delete review**: grid of marked photos, tap to keep, *Delete all* with one iOS confirmation (photos go to Recently Deleted for 30 days).
- **Change photo every hour** switch (iOS limits how often widgets refresh on their own; taps are always instant).
- **Tinted / clear Home Screens** (iOS 18+): photos are set to stay in full colour.

## Choices made for the open questions

- **Photos only.** Videos are left out. Live Photos are included and shown as stills.
- **Undo is included**, on the Large widget by default, and can go in any slot.
- **Name**: working name "Photo Shuffle". Change the display name with the `INFOPLIST_KEY_CFBundleDisplayName` build setting.
- **Pricing**: not built in; it's a free app for now.
- **One shared shuffle**: all Photo Shuffle widgets share one list and position. Each widget can still have its own album and buttons.

## Things to check on a real device

- Memory with tens of thousands of photos and big iCloud libraries (risk 2).
- That no permission pop-up appears for Delete (album), Favourite or Add to album (risk 3).
- How the widget looks in tinted and clear (Liquid Glass) Home Screen modes.
- The app icon is a simple placeholder in `App/Assets.xcassets/AppIcon`; swap in your own 1024×1024 PNG.
