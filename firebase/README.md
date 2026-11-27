# Firebase Setup & RBAC Security Configuration

## 1. Connect Firebase to the iOS App (`GoogleService-Info.plist`)
1. Create a Firebase project in the Firebase Console and register an iOS app with bundle ID `com.craftstock.ArtCraftInventory` (matching your Xcode target).
2. Enable **Authentication → Email/Password**.
3. Create a **Cloud Firestore** database.
4. Download `GoogleService-Info.plist` and drag it into `ArtCraftInventory/ArtCraftInventory/` in Xcode (ensure **Add to targets: ArtCraftInventory** is checked).
5. `ArtCraftInventoryApp.swift` safely checks `Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist")` before calling `FirebaseApp.configure()`, preventing crashes in previews or pre-configured builds.

## 2. Deploy Security Rules & Cloud Functions
```bash
firebase deploy --only firestore:rules
cd firebase/functions && npm install && cd ../..
firebase deploy --only functions
```

## 3. Securely Provision an Administrator (No Hardcoded Credentials)
Admin sign-up is intentionally disabled in the iOS app. To promote a verified Firebase Auth user to `admin`:
1. Create the user in Firebase Console → Authentication (with a verified email) or register normally and verify email.
2. Run the Admin SDK script from a trusted machine:
   ```bash
   GOOGLE_APPLICATION_CREDENTIALS=/path/to/serviceAccount.json node firebase/scripts/grantAdminRole.js <UID>
   ```
3. The script sets `{ admin: true, role: "admin" }` custom claims and updates `users/{uid}.role = "admin"`.
