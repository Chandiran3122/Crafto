# Craft Inventory – Art & Craft Supply Inventory Manager (SwiftUI, MVVM)

Project #21 · iPhone + iPad · Portrait only · iOS 17+ · Xcode 16+ · Swift 5 mode · zero third-party dependencies

## Run it
1. Unzip and double-click `ArtCraftInventory.xcodeproj` (requires **Xcode 16 or newer**).
2. Select the `ArtCraftInventory` target → *Signing & Capabilities* → choose your **Team**
   (needed only for a physical device; the Simulator runs without it). Change the bundle ID
   `com.example.ArtCraftInventory` to your own if Xcode asks.
3. Pick an iPhone or iPad simulator and press **Run (⌘R)**.

Simulator Face ID: *Features ▸ Face ID ▸ Enrolled*, then *Matching Face* to unlock.
First launch asks you to create the fallback studio login (username ≥ 3 chars, password ≥ 6 chars
with a letter and a number). Sample supplies are seeded once so the UI is populated.

## Architecture (MVVM + repository)
```
App/            App entry, RootView (lock/unlock + privacy shield), MainTabView
Core/
  Models/       Supply, SupplyCategory, StockStatus, SampleData      (pure Foundation)
  Services/     SupplyRepository (protocol) → FileSupplyRepository / InMemory
                SupplyStore (single source of truth, ObservableObject)
                BiometricService (LocalAuthentication), KeychainService, CredentialStore
  Design/       Theme, Color+Hex, ModelPresentation, reusable Components/
  Utilities/    CredentialValidator, String+Trimmed
Features/       one folder per feature, each with View + ViewModel (+ row/helper views)
  Auth · Dashboard · SupplyList · SupplyDetail · SupplyForm (add + edit) · Settings
```
Data flow: `View → ViewModel (intent) → SupplyStore → SupplyRepository (JSON file)`;
`SupplyStore.$supplies` (Combine) flows back to every ViewModel, so Dashboard, List and Detail
stay in sync automatically.

## Requirement coverage
| # | Feature | Where |
|---|---------|-------|
| 1 | Biometric auth + local fallback login | `Features/Auth`, `Core/Services/BiometricService`, `CredentialStore` |
| 2 | Dashboard (total, low stock, zones, recent) | `Features/Dashboard` |
| 3 | Supply list (name, category, drawer, status) | `Features/SupplyList` |
| 4 | Add supply | `Features/SupplyForm` (`.add`) |
| 5 | Supply details | `Features/SupplyDetail` |
| 6 | Edit supply (status, relocate bin, notes) | `Features/SupplyForm` (`.edit`) |
| 7 | Delete supply | swipe action in list + menu in detail, both confirmed |
| 8 | Search & filter | list `.searchable` (name/shade/brand/code) + category chips + status filter + sort |
| 9 | Stock status tracking | `StockStatus`, `StatusSelector`, list swipe shortcuts |

Guidelines: portrait only, MVVM, multi-file features, vector SF Symbols + one 1024 px icon (lightweight assets),
app icon included, card/list UI, `NavigationStack` per tab, state via `@StateObject` / `@Published` / `ObservableObject`.

## Security notes
* Fallback password is never stored; a salted, 10 000-round SHA-256 hash lives in the Keychain
  (`WhenUnlockedThisDeviceOnly`). For a production release, move to PBKDF2/Argon2.
* Supply JSON is written with `.completeFileProtection`.
* App re-locks when backgrounded and shows a privacy shield in the app switcher.

## Extending
* New storage backend (SwiftData / CloudKit / REST): implement `SupplyRepository` and inject into `SupplyStore`.
* Unit tests: view models take their dependencies through `init`, and `InMemorySupplyRepository` is ready for tests.
