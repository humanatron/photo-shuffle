# Getting Photo Shuffle onto your iPhone and iPad with TestFlight (no Mac needed)

GitHub builds the app on a Mac in the cloud every time the code changes, and uploads it to TestFlight. You install it from the TestFlight app. Everything below works in Safari on an iPad or iPhone. It's a one-time setup.

Use the **same values everywhere**. Write these down as you go:

| Name | Example | Where you get it |
|---|---|---|
| Bundle prefix | `com.chrisapps` | You make it up (step 2). Something unique to you, lower case, no spaces |
| Team ID | `AB12CD34EF` | Step 1 |
| Key ID | `2X9R4HXF34` | Step 5 |
| Issuer ID | `57246542-96fe-1a63-e053-0824d011072a` | Step 5 |

## 1. Join the Apple Developer Program

1. Go to **developer.apple.com/programs/enroll** (or use the Apple Developer app) and sign up as an Individual. It's $99 USD a year.
2. Approval usually takes from a few minutes to two days. You'll get an email.
3. Once approved, go to **developer.apple.com/account**, scroll to **Membership details**, and copy your **Team ID**.

## 2. Register the app's IDs

At **developer.apple.com/account/resources/identifiers** (Certificates, Identifiers & Profiles → Identifiers):

1. Tap **+**, choose **App Groups**, Continue. Description `Photo Shuffle group`, identifier `group.<prefix>.photoshuffle` (for example `group.com.chrisapps.photoshuffle`). Register.
2. Tap **+**, choose **App IDs** → **App**. Description `Photo Shuffle`, **Explicit** Bundle ID `<prefix>.photoshuffle`. In the capability list tick **App Groups**. Continue, Register.
3. Tap **+** again, **App IDs** → **App**. Description `Photo Shuffle Widget`, Bundle ID `<prefix>.photoshuffle.widgetext`. Tick **App Groups**. Register.
4. Open each of the two App IDs, tap **Configure** (or Edit) next to App Groups, tick the group from step 1, Save.

## 3. Create the app in App Store Connect

1. Go to **appstoreconnect.apple.com** → **Apps** → **+** → **New App**.
2. Platform **iOS**. Name: anything not taken on the App Store, for example `Photo Shuffle Widget`. Language: English. Bundle ID: pick `<prefix>.photoshuffle`. SKU: `photoshuffle`. User Access: Full Access. Create.

Nothing is published. The app stays private until you submit it for review, which you don't need to do for TestFlight.

## 4. (Nothing to do here)

The build already declares it uses no special encryption, so TestFlight won't ask export questions.

## 5. Make an API key so GitHub can sign the app

1. In App Store Connect → **Users and Access** → **Integrations** tab → **App Store Connect API** → **Team Keys**. (The first time, tap *Request Access* and accept.)
2. Tap **+**. Name `GitHub`, Access **Admin**. Generate. Admin is needed so the build can create its own signing certificate.
3. Copy the **Issuer ID** (top of the page) and the key's **Key ID**.
4. Tap **Download** next to the key. You can only download it once. It saves a file like `AuthKey_2X9R4HXF34.p8` in the Files app's Downloads folder.
5. To copy what's in it: in the Files app, long-press the file → **Rename** → add `.txt` to the end, then tap it to open, select all, copy. Keep the file somewhere safe; it's a password.

## 6. Give GitHub the keys

On github.com, open the **photo-shuffle** repo → **Settings** → **Secrets and variables** → **Actions**.

On the **Secrets** tab, tap **New repository secret** four times:

| Name | Value |
|---|---|
| `ASC_KEY_ID` | Key ID |
| `ASC_ISSUER_ID` | Issuer ID |
| `ASC_KEY_P8` | The whole text of the .p8 file, including the `-----BEGIN PRIVATE KEY-----` and `-----END PRIVATE KEY-----` lines |
| `TEAM_ID` | Team ID |

On the **Variables** tab, tap **New repository variable**: name `BUNDLE_ID_PREFIX`, value your prefix (for example `com.chrisapps`, no `group.` and no `.photoshuffle`).

## 7. Run the build

1. In the repo, tap **Actions** → **iOS build** → **Run workflow** → Run.
2. It takes about 10 to 20 minutes. A green tick on *Upload to TestFlight* means it's on its way to Apple.
3. Apple then processes it for another 5 to 30 minutes. You get an email when it's ready.

## 8. Install it

1. App Store Connect → your app → **TestFlight** tab → **Internal Testing** → **+** to make a group (for example `Me`), and add yourself as a tester.
2. Install the **TestFlight** app from the App Store on your iPhone and iPad, sign in with the same Apple ID, and tap **Install** next to Photo Shuffle.
3. Open the app, allow full Photos access, start a shuffle, then add the widgets (see the README's *First thing to test*).

Each new build installs over the old one from TestFlight. Builds last 90 days.

## How signing works (for reference)

Each build makes a temporary Apple Distribution certificate and App Store profiles through the API key, signs the app, uploads it, and then revokes the certificate. No Mac or registered devices are needed, and builds already in TestFlight keep working. The widget's App ID is `<prefix>.photoshuffle.widgetext`; the build registers it if it's missing, but you have to tick the App Group on it once by hand, because Apple doesn't allow that through the API.

## If something goes wrong

Tell Claude in the project thread. It can read the GitHub build logs and fix the code or settings. The most likely problems:

- **Bundle ID or App Group mismatch**: the prefix in step 6 must match steps 2 and 3 exactly.
- **"No Accounts" or "not authorized" signing errors**: the API key needs **Admin** access.
- **Build minutes**: private repos get a monthly allowance of free GitHub Actions minutes, and Mac minutes use it up faster. GitHub shows usage under your account's **Settings → Billing**.
