# StickerLog

An iOS app for keeping track of a sticker stock: how many of each sticker you have, what they're worth, and what you sold at which event (a market, a fair). Every change to a sticker's quantity is logged, so each sticker has a full history and each event has a sales total.

- **Platform:** iOS 18, SwiftUI, SwiftData (no third-party dependencies)
- **Currency:** euro only
- **Look:** light mode only. White screens, mint cards and form rows, and a green tint (#2E7D55). The colors and the `mintCard` helper live in `Helpers/Formatters.swift`. Red marks removals, errors and drafts.
- **Storage:** on-device SwiftData store

To build it, see [MAC_SETUP.md](MAC_SETUP.md). The project was written on Windows and has no `.xcodeproj` in the repo; you create one in Xcode and add the source folders by hand. Any new `.swift` file therefore has to be added to the Xcode project manually.

> **The app has real data on a phone.** Do not rename, remove or change the type of any stored SwiftData property. Add computed properties in extensions instead. A schema change needs a planned migration.

---

## Data model

Three SwiftData models in `Models/`, registered in `StickerLogApp.swift`.

### `Sticker`

| Property | Type | Notes |
|---|---|---|
| `id` | `UUID` | |
| `name` | `String` | Trimmed on creation |
| `photoData` | `Data?` | `@Attribute(.externalStorage)`; downscaled JPEG, longest side ≤ 1024 px |
| `unitPrice` | `Decimal` | Current price in EUR, rounded to 2 decimals |
| `currentUnits` | `Int` | Running stock count; see the invariants below |
| `dateCreated` | `Date` | |
| `isDraft` | `Bool` | Default `false`; added after release, so it must keep its default. `true` for an imported photo still waiting for details |
| `logEntries` | `[LogEntry]` | Cascade delete, inverse of `LogEntry.sticker` |

Computed (not stored):

- `totalValue`: `currentUnits × unitPrice`
- `lastUpdated`: the latest of `dateCreated` and its log entries' dates

### `LogEntry`

One change to a sticker's quantity.

| Property | Type | Notes |
|---|---|---|
| `id` | `UUID` | |
| `quantityChange` | `Int` | Positive for added units, negative for sales and corrections |
| `date` | `Date` | |
| `type` | `LogEntryType` | `.added`, `.sale` or `.correction` |
| `priceAtTime` | `Decimal?` | The sticker's `unitPrice` when sold; `nil` unless `.sale` |
| `sticker` | `Sticker?` | |
| `event` | `Event?` | Only set for sales |

### `Event`

A place where stickers were sold.

| Property | Type | Notes |
|---|---|---|
| `id` | `UUID` | |
| `name` | `String` | Unique, case-insensitive (enforced in the Remove Units form) |
| `dateCreated` | `Date` | |
| `logEntries` | `[LogEntry]` | Inverse of `LogEntry.event` |

Computed: `totalUnitsSold` and `totalValue`, counting only sales whose sticker still exists.

---

## Core rules and invariants

The compiler doesn't enforce these, and breaking them silently corrupts data. `Tests/RecordAndParsingTests.swift` checks rules 1, 3, 4, 5 and 7.

1. **`currentUnits` always equals the sum of the sticker's `LogEntry.quantityChange` values.** It is changed only by `Sticker.record(_:type:event:)`, which also creates the matching `LogEntry` and saves. Never write to `currentUnits` directly, and never add a UI field that edits it.
2. **Stock never goes negative.** `record()` refuses a change that would take `currentUnits` below 0, and the Remove Units form won't let you remove more than are in stock.
3. **Sales snapshot the price.** `record()` sets `priceAtTime = unitPrice` on a sale. Event totals use `priceAtTime`, so editing a sticker's price later doesn't change past event revenue.
4. **Corrections never belong to an event.** A `.correction` entry always has `event == nil` and no price, even if an event is passed to `record()`. Corrections show in the sticker's history, never in event views.
5. **Deleting a sticker cascades to its log entries.** SwiftData deletes them through the cascade rule; don't delete them by hand first. Its sales disappear from event totals too. The detail screen deletes only after it has left the screen, so no view renders a deleted model.
6. **A new sticker with 0 units gets no history entry.** With a starting quantity above 0, its first entry is an `.added` one.
7. **A draft is an empty shell until completed.** It has `name ""`, `unitPrice 0`, `currentUnits 0` and no log entries, so it can never be in an event. It's completed only by `Sticker.completeDraft(name:unitPrice:initialUnits:)`. That sets the fields and `isDraft = false`, then records the starting quantity through `record()`, following rule 6.
8. **A draft never opens the sticker detail screen.** Add Units and Remove Units can't run on an incomplete sticker. Drafts are left out of the Inventory header totals and search results.

### Input rules (`Helpers/Formatters.swift`)

- **Prices** (`Decimal(userInput:)`) accept `,` or `.` as the decimal separator whatever the locale, reject anything else (letters, signs, thousands separators), and round to 2 decimals (half up). `inputString` formats a price back so that it always parses again.
- **Quantities** (`Int(quantityInput:)`) are whole numbers from 0 to 100,000 (`Int.maxStickerQuantity`) per entry.
- **Money** is shown with the `.eur` currency format style.

---

## Screens

A `TabView` with two tabs (`Views/ContentView.swift`).

### Inventory tab

- **Inventory** (`InventoryView`): a two-column grid of sticker cards with photo, name, units and value.
  - **Drafts** come first, in import order. Their cards show "Missing details" in red and "–" for units and value.
  - **Header:** Items (distinct stickers), Total Units and Total Value, always for the whole inventory, drafts excluded.
  - **Banner:** a red "N stickers need details" banner under the header while any drafts exist.
  - **Search:** filters by name, ignoring case and accents, and never shows drafts. Shows "No stickers match" when nothing matches.
  - **Sort menu:** Name (A–Z), Last updated (the default), Quantity high→low or low→high, Total value high→low or low→high. Ties are ordered by name. The choice is saved in `@AppStorage("inventorySort")`.
  - **+ menu:**
    - **New Sticker** opens the New Sticker form.
    - **Import Photos** opens a multi-select photo picker and creates one draft per photo. Loading and downscaling run off the main thread, and the drafts are saved once at the end.
  - **Tapping a sticker** opens its detail screen. **Tapping a draft** opens Complete Sticker.
- **New Sticker** (`AddStickerView`): photo picker, name, unit price, starting quantity.
- **Complete Sticker** (`AddStickerView(draft:)`): the same form and validation as New Sticker, prefilled with the draft's photo, which you can replace. It also has a **Delete Draft** button.
- **Sticker detail** (`StickerDetailView`):
  - Photo and an editable unit price, saved when the field loses focus or you leave the screen.
  - Units and Total Value stats.
  - Add Units and Remove Units buttons.
  - A history list, newest first.
  - A delete button with a confirmation.
- **Add Units** (`AddUnitsView`): records an `.added` entry.
- **Remove Units** (`RemoveUnitsView`): records a sale against an existing event or a new one, or a correction with no event. It defaults to the newest event when there is one.

### Events tab

- **Events** (`EventsListView`): events newest first, each with units sold and value.
- **Event detail** (`EventDetailView`): units sold and total value, then a row per sticker sold with quantity and value, from the snapshotted prices.

---

## Folder structure

```
StickerLog/
├── StickerLogApp.swift            App entry point, ModelContainer setup
├── Models/
│   ├── Sticker.swift              Sticker model, record(), computed totals
│   ├── LogEntry.swift             One quantity change
│   ├── LogEntryType.swift         added / sale / correction
│   └── Event.swift                Event model and sales totals
├── Views/
│   ├── ContentView.swift          Tab bar
│   ├── Inventory/
│   │   ├── InventoryView.swift    Grid, search, sorting (StickerSort), photo import
│   │   ├── StickerCardView.swift  Grid card
│   │   └── AddStickerView.swift   New / Complete Sticker form, photo downscaling
│   ├── StickerDetail/
│   │   ├── StickerDetailView.swift
│   │   ├── AddUnitsView.swift
│   │   ├── RemoveUnitsView.swift
│   │   └── HistoryRowView.swift
│   ├── Events/
│   │   ├── EventsListView.swift
│   │   └── EventDetailView.swift
│   └── Shared/
│       ├── StatsHeader.swift      Row of stat cells used on several screens
│       └── StickerPhotoView.swift Photo or placeholder, clipped to its frame
├── Helpers/
│   └── Formatters.swift           EUR format, price and quantity parsing, theme colors
├── Tests/
│   └── RecordAndParsingTests.swift  Swift Testing: invariants, drafts, parsing, sorting
└── MAC_SETUP.md                   Xcode setup on a Mac
```
