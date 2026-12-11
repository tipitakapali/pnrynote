# pnryNote

A private, Twitter/X-style personal notes & URL-saving app for **iOS** (Swift/SwiftUI + Share Extension) and **Web** (static HTML/CSS/JS), backed by **Google Firebase** (Auth, Cloud Firestore, Hosting) **100% on the free Spark plan** — no Cloud Storage or Blaze billing account required. Attached images (up to 4 per note) are automatically compressed client-side and stored directly in Firestore.

## Project Layout

```text
pnryNote_Firebase/
├── firebase.json                 # Firebase Hosting & Firestore config
├── firestore.rules               # Per-user private Firestore security rules
├── firestore.indexes.json
├── .firebaserc.example
├── docs/                         # Static HTML/CSS/JS web app (zero build step; GitHub Pages / Hosting)
│   ├── index.html
│   ├── styles.css
│   ├── app.js
│   ├── firebase-config.js        # Firebase Web config (committed for GitHub Pages; replace when forking)
│   ├── firebase-config.example.js
│   └── favicon.svg
└── ios/                          # Native SwiftUI iOS app + Share Extension
    ├── pnryNote.xcodeproj
    ├── Config/                   # Base.xcconfig + Local.xcconfig.example (Local.xcconfig is gitignored)
    ├── Shared/                   # Shared models, parser, Firebase bootstrap & repo
    ├── pnryNote/                 # Main iOS app target (com.pnrynote.app)
    └── pnryNoteShareExtension/   # Share Extension (com.pnrynote.app.ShareExtension)
```

---

## 1. Firebase Console Setup (Free Spark Plan)

1. Go to [Firebase Console](https://console.firebase.google.com/) and create a project (e.g. `pnrynote`).
2. **Authentication** → **Sign-in method** → enable **Google**.
3. **Firestore Database** → **Create database** (start in production mode).
4. Deploy the security rules from this repo:
   ```bash
   cp .firebaserc.example .firebaserc
   # Edit .firebaserc with your Firebase project ID
   npx firebase-tools login
   npx firebase-tools deploy --only firestore
   ```

---

## 2. Web App Setup & Hosting

1. In Firebase Console → **Project Settings** → **Your apps** → **Add app** → **Web**.
2. Copy `docs/firebase-config.example.js` to `docs/firebase-config.js` (gitignored) and paste your `firebaseConfig` object.
3. Test locally:
   ```bash
   python3 -m http.server 8080 --directory docs
   ```
   Open `http://localhost:8080`. (Note: you can also click **Try Local Demo Mode** before configuring Firebase.)
4. In Firebase Console → **Authentication** → **Settings** → **Authorized domains**, ensure `localhost` and your `.web.app` / `.firebaseapp.com` domains are listed.
5. Deploy to Firebase Hosting:
   ```bash
   npx firebase-tools deploy --only hosting
   ```

---

## 3. iOS App & Share Extension Setup

1. In Firebase Console → **Project Settings** → **Your apps** → **Add app** → **iOS**:
   - **Apple bundle ID**: `com.pnrynote.app`
   - Download `GoogleService-Info.plist` and place it at `ios/pnryNote/GoogleService-Info.plist` (gitignored; see `GoogleService-Info.plist.example`).
2. Copy `ios/Config/Local.xcconfig.example` to `ios/Config/Local.xcconfig` (gitignored) and set:
   - `DEVELOPMENT_TEAM` to your Apple Developer Team ID
   - `REVERSED_CLIENT_ID` to the `REVERSED_CLIENT_ID` value from your `GoogleService-Info.plist`
3. Open `ios/pnryNote.xcodeproj` in Xcode:
   - Wait for Swift Package Manager to resolve `firebase-ios-sdk` and `GoogleSignIn-iOS`.
   - Select **both** `pnryNote` and `pnryNoteShareExtension` targets → **Signing & Capabilities** → select your **Paid Apple Developer Team**.
   - Confirm **App Groups** (`group.com.pnrynote.app`) and **Keychain Sharing** (`$(AppIdentifierPrefix)com.pnrynote.shared`) are enabled on both targets.
4. Build and run `pnryNote` on your iPhone. Sign in with Google once, then you can share URLs, text, and images from Safari, YouTube, or any app directly into `pnryNote`.
