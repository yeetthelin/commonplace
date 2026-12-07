# Commonplace — design.md

Instructions for Claude Code. Read this whole file before writing code. When something here conflicts with your instincts, this file wins. When something is missing, pick the simplest option, note it in `DECISIONS.md`, and continue.

## 1. What we're building

Commonplace is an **iOS proof-of-concept** for a course final project (CSCI 1377, Tools for Thought, hypertext theme). It helps people stop losing screenshots: save a screenshot, optionally file it into collections, optionally add a note about *why* it was saved, and optionally lift a region ("clip") out of it while keeping a live link back to the full screenshot.

Core idea: **the same screenshot can live in many collections and connect to many notes and clips.** Those links are the "hypertext."

This is an MVP. It is judged on working end-to-end flows and a clear demo, not polish or scale. Prefer boring, simple code. Do not add features not listed here.

**Workflow model:** Capture → Collect → Distill (optional) → Compose (optional). Saving must never *require* more than one tap after import; every extra step is optional.

## 2. Tech constraints

- iOS 17.0+ (required for SwiftData and `@Observable`). Swift 5.9+, Xcode 15+/16.
- SwiftUI only for UI. UIKit only where unavoidable (share extension host, responder-chain URL open, `PHPicker` if needed).
- SwiftData for metadata and relationships. **Image bytes are never stored in SwiftData**; they live as files.
- Apple Vision (`VNRecognizeTextRequest`, `.accurate`) for on-device OCR. No network calls, no third-party dependencies, no analytics, no accounts, no AI/LLM features inside the app.
- Target device: a real iPhone, portrait only. iPad/Mac/landscape are out of scope.
- Light and dark mode should both look acceptable via system colors; no custom theming required.

## 3. Project structure

Use a local Swift package for logic shared by the app and the share extension.

```
Commonplace/
├── Commonplace.xcodeproj
├── CommonplaceCore/                  # local Swift package (no SwiftUI views)
│   ├── Package.swift                 # platforms: iOS 17, macOS 14 (so `swift test` runs on the Mac)
│   ├── Sources/CommonplaceCore/
│   │   ├── Models/                   # SwiftData @Model classes
│   │   ├── Storage/                  # ImageStore, SharedContainer, ModelContainer factory
│   │   ├── OCR/                      # OCRService
│   │   ├── Services/                 # ImportService, ClipService, SearchService, OrderingService
│   │   └── Geometry/                 # NormalizedRect + crop math
│   └── Tests/CommonplaceCoreTests/
├── Commonplace/                      # app target
│   ├── CommonplaceApp.swift
│   ├── Views/ (Inbox, Collections, Search, CaptureDetail, ClipEditor, ClipDetail, Components)
│   └── Resources/
├── CommonplaceShare/                 # Share Extension target
│   ├── ShareViewController.swift     # UIKit host -> UIHostingController
│   └── ShareView.swift               # SwiftUI UI
├── design.md
├── PROMPTING_PLAN.md
└── DECISIONS.md                      # you maintain this: one line per judgment call
```

Rules:
- Anything needed by both targets (models, storage, OCR, import) lives in `CommonplaceCore`. Keep it free of UIKit/SwiftUI so it builds and tests on macOS. Use `CGImage` / `ImageIO` in core, not `UIImage`.
- The app and extension share one SwiftData store and one image folder through an **App Group** (`group.<bundle-prefix>.commonplace`; read the real ID from the entitlements file, don't hardcode a guess).

## 4. Domain model

Four user-facing objects: **Capture, Collection, Clip, Note.** One join model, `CollectionItem`, handles membership and ordering.

All models: `id: UUID`, `createdAt: Date`. Relationships use SwiftData `@Relationship` with explicit delete rules.

### Capture — a complete screenshot
| Field | Notes |
|---|---|
| `imageFilename: String` | Relative to the shared `Captures/` folder. Original, full-resolution. |
| `thumbFilename: String` | ~600px longest side, JPEG. |
| `title: String?` | Optional, user-entered. |
| `capturedAt: Date?` | Original creation date from PHAsset or image metadata if available, else nil. |
| `importedAt: Date` | |
| `lastOpenedAt: Date?` | Updated whenever capture detail opens. |
| `pixelWidth`, `pixelHeight: Int` | |
| `ocrText: String` | Full text, empty until OCR finishes. |
| `ocrStatus: enum` | `.pending, .done, .failed` |
| `sourceApp: String?`, `sourceURL: URL?` | **Best-effort only.** Populate from the share extension's `NSItemProvider` items when present (URLs shared alongside an image). Screenshots usually carry no source; nil is normal. |
| `clips: [Clip]` | cascade delete |
| `notes: [Note]` | cascade delete |
| `items: [CollectionItem]` | cascade delete (removing a capture removes it from all collections) |
| `wantsClipOnOpen: Bool` | Default false. Set by the share extension's "Lift a detail" so the app opens the Clip Editor for this capture, then clears it. |

**Inbox** = captures with zero `items`. This is a query, not a stored flag.

### Clip — a region of a capture
| Field | Notes |
|---|---|
| `capture: Capture` | Required. A clip is never an orphan; deleting the capture deletes its clips. |
| `rectX, rectY, rectW, rectH: Double` | **Normalized 0...1** in the capture's *upright* pixel space (top-left origin). Wrap as `NormalizedRect`. |
| `ocrText: String` | OCR run on the cropped region only. |
| `title: String?` | Optional. |
| `notes: [Note]`, `items: [CollectionItem]` | cascade |

Clips are **not** stored as image files. Render them on demand by cropping the source image with the normalized rect, and cache thumbnails in memory (`NSCache`). One capture can have many clips.

### Collection
`name: String`, `items: [CollectionItem]` (cascade), `notes: [Note]` (notes attached to the collection itself). Names need not be unique. Deleting a collection deletes items/join rows only, never captures or clips.

### Note
`body: String`, plus optional parents: `capture`, `clip`, `collection`. A note attached to a capture/clip/collection is an annotation. A note can *also* be placed into a collection as a standalone item (see CollectionItem, kind `.note`); in that case the note has no capture/clip/collection parent.

### CollectionItem — membership + order + "why it belongs here"
| Field | Notes |
|---|---|
| `collection: Collection` | Required. |
| `kind: enum` | `.capture, .clip, .note` |
| `capture: Capture?`, `clip: Clip?`, `note: Note?` | Exactly one is non-nil, matching `kind`. Enforce in the creation helper. |
| `sortIndex: Int` | Manual order within the collection. |
| `reason: String?` | Optional "why this belongs in this collection." This is per-membership: the same capture can have different reasons in different collections. |

Allow the same capture/clip in many collections, but not twice in the *same* collection (enforce in service layer).

### Relationship summary (this is the hypertext)
```
Collection ─< CollectionItem >─ Capture ─< Clip
                    │               │        │
                    └──── Note ─────┴────────┘
```
Backlinks needed:
- Clip → its source Capture
- Capture → its clips, its collections, its notes
- Item → its collection

## 5. Storage

- `SharedContainer.url` = App Group container. Store at `…/Commonplace.store` (SwiftData) and `…/Captures/` (images).
- `makeModelContainer()` in core builds the `ModelContainer` with `ModelConfiguration(url:)` pointing at the group container. Both the app and the extension call it.
- `ImageStore`: `save(data:) -> (imageFilename, thumbFilename, width, height)`, `loadImage(filename:) -> CGImage`, `delete(...)`. Normalize EXIF orientation at import so all later math is in upright space. Keep original bytes' format (PNG/JPEG/HEIC → write as-is; thumbnail as JPEG).
- Filenames are `<uuid>.<ext>`. The DB stores filenames only, never absolute paths (container paths change between installs).
- Do not store large blobs in SwiftData.

## 6. Services (all in core, all unit-testable)

- **ImportService**: `importImage(data:, sourceApp:, sourceURL:, collection:) -> Capture`. Writes files, inserts `Capture` immediately (`ocrStatus = .pending`), optionally adds a `CollectionItem`, saves context, **returns before OCR finishes**. Then kicks off OCR in a detached task and updates the capture when done. Saving must feel instant.
- **OCRService**: `recognizeText(in: CGImage) async throws -> String` using `VNRecognizeTextRequest`, `.accurate`, `usesLanguageCorrection = true`. Join lines with `\n`. Must run off the main thread.
- **ClipService**: `createClip(from capture:, rect: NormalizedRect) async -> Clip`. Validates rect (min size ~2% of each dimension, clamped to 0...1), inserts clip, crops via `CGImage.cropping`, runs OCR on the crop, stores text. `cropImage(capture:, rect:) -> CGImage` for rendering.
- **CollectionService / OrderingService**: add item (appends `sortIndex = max+1`), remove item, move items (rewrite contiguous sortIndex values), add standalone note, create/rename/delete collection.
- **SearchService**: `search(_ query: String) -> SearchResults`. Case- and diacritic-insensitive substring match over: capture `ocrText` + `title` + `sourceApp`/`sourceURL`, clip `ocrText` + `title`, note `body`, collection `name`. Group results by type. A simple in-memory filter over fetched models is acceptable at this scale; don't build an index.

## 7. Screens and flows

Tab bar with three tabs: **Inbox, Collections, Search.**

### 7.1 Import (in-app)
- Inbox has a "+" button → `PhotosPicker` (multi-select allowed, images only). Each selected image is imported immediately via `ImportService`. Duplicates are not detected (out of scope).
- After import the user is *not* forced into any flow. New items appear at the top of Inbox. Tapping an item opens Capture Detail.

### 7.2 Post-save actions (shared design for in-app single import and the share extension)
Immediately after a single image is saved, show a compact sheet with:
1. **Collection picker** (multi-select chips + "New collection"). Optional. Leaving empty → stays in Inbox.
2. Three buttons: **Lift a detail**, **Add note**, **Done**.
   - *Add note* reveals a text field inline (optionally prefilled prompt: "Why did you save this?").
   - *Lift a detail* opens the Clip Editor (in-app) or hands off to the app (extension; see §8).
   - *Done* dismisses. The screenshot is already saved; Done never "commits" anything.

For multi-select picker imports, skip the sheet and just import to Inbox.

### 7.3 Inbox
- Grid of capture thumbnails, newest first (by `importedAt`).
- Shows only captures with no collection membership.
- Swipe/long-press: "Add to collection…", "Delete".
- Empty state with short explanation and an Import button.

### 7.4 Collections
- List of collections with item count and a cover thumbnail (first item).
- "+" creates a collection (alert with a name field).
- **Collection Detail**: ordered list of items (capture thumb, clip crop, or note card), each showing its optional `reason`. Edit mode enables **drag-to-reorder** (`.onMove`) and delete-from-collection. Toolbar: "Add" → choose existing captures/clips from a picker sheet, or "New note" → standalone note item. Collection-level notes shown at top.
- Tapping an item opens Capture Detail / Clip Detail / note editor. Context menu: "Edit reason".

### 7.5 Capture Detail (the hub)
- Large image. **Source Map**: translucent rounded rectangles overlaid on the image for each clip (positions from normalized rects, scaled to the displayed image frame). Tapping a box opens that clip. Clips are also listed below as a horizontal strip.
- Sections: Title (editable), Notes (list + add), Collections it belongs to (chips; tap to open; add/remove), Clips, Recognized text (collapsed, selectable), Metadata (imported/captured/last-opened dates, dimensions, source app/URL if present).
- Toolbar: "Lift a detail" → Clip Editor.
- Sets `lastOpenedAt = .now` on appear.

### 7.6 Clip Editor
- Shows the capture fit-to-screen. User drags to draw a rectangle; drag the rectangle to move, drag corner handles to resize. Dim everything outside it. "Save clip" / "Cancel". Rect is converted to normalized coordinates relative to the *displayed image frame*, not the view. Take care with aspect-fit letterboxing.
- Manual rectangle only. No auto-detection, no freeform lasso.
- On save: `ClipService.createClip`, then return to Capture Detail with the new box visible on the Source Map. Offer a quick "Add note" on the clip.

### 7.7 Clip Detail
- Cropped image, editable title, notes, OCR text, collections it's in.
- Prominent **"View in source"** backlink → Capture Detail with that clip's box highlighted on the Source Map.

### 7.8 Search
- One text field, live results grouped: Captures, Clips, Notes, Collections. Each result row shows a thumbnail/snippet with the matched text emphasized if feasible (optional). Tap to open the object. Empty query shows nothing (or recent captures).

## 8. Share Extension

Goal: from Photos, Safari, or any app, tap Share → Commonplace → screenshot is saved immediately.

- Activation rule: `NSExtensionActivationSupportsImageWithMaxCount = 1` (single image; keep it simple). Also accept a `public.url` item *alongside* an image to fill `sourceURL`.
- `ShareViewController` extracts image data from `NSItemProvider` (`public.image`, loading as `Data`; fall back to `UIImage` → PNG). **Save immediately** via `ImportService` (shared App Group store) before showing UI, then show `ShareView` (SwiftUI) with the post-save sheet from §7.2: collection picker, Add note, Lift a detail, Done.
- Memory limit: extensions are killed around ~120 MB. Downsample for any *preview* shown in the extension; never decode the full bitmap just to display. OCR for extension imports should **not** run inside the extension. Leave `ocrStatus = .pending`; the main app finds pending captures on launch/foreground and processes them.
- **Lift a detail in the extension**: the extension cannot present the full Clip Editor comfortably. Implement as: dismiss the extension, and attempt to open the main app via `commonplace://capture/<uuid>?action=lift` (custom URL scheme, opened through the UIResponder-chain `openURL` workaround, since `extensionContext.open` doesn't work for Share extensions). If opening fails, the capture just sits in the Inbox, which is an acceptable fallback. The app handles the URL in `.onOpenURL`, navigates to the capture, and presents the Clip Editor.
- Concurrency: the app and the extension may both touch the store. Use short-lived `ModelContext` instances in the extension and save before dismiss.

## 9. Pending-work reconciliation

On app launch and on scene `.active`, run `ImportService.processPendingOCR()` which finds captures with `ocrStatus == .pending` (or `.failed`, retry once) and runs OCR, updating them. Capture rows should display fine with empty OCR text; search simply won't match them until OCR completes.

## 10. Non-goals (do not build)

Collaboration, sharing/public collections, iCloud/CloudKit sync, automatic moodboards, reminders/notifications, AI/LLM classification or tagging, a native desktop/Mac app or a freeform canvas inside the iOS app (the desktop view is the one-way exported Collection Map in §14 only), syncing or importing edits back from the desktop, user-drawn links between arbitrary cards, auto-detection of regions, tags/folders hierarchy, nested collections, duplicate detection, undo/redo, export (other than the §14 map), onboarding, settings screen, localization, iPad layouts, accessibility beyond SwiftUI defaults (but do add `accessibilityLabel`s to image-only buttons).

## 11. Quality bar

- `xcodebuild` builds both the app and extension with **zero errors** and no new warnings you introduced.
- `swift test` in `CommonplaceCore` passes. Required tests: normalized-rect clamping and crop math (including aspect/letterbox conversion helper), ordering/move reindexing, no-duplicate-in-collection rule, search matching (case/diacritic), delete cascades (capture → clips/items/notes; collection → items only), ImportService creating a capture without waiting on OCR (OCR can be tested with a generated image containing text).
- No force-unwraps (`!`) outside tests and previews. No `print` debugging left behind.
- Keep files small (< ~300 lines). Prefer small composable views.
- Every phase ends in a working, runnable app. Don't leave the build broken between phases.
- Use `#Preview` with an in-memory container and a seed helper, so views can be previewed without the device.

## 12. Demo data

Provide a `SeedData` helper (debug-only, behind a hidden long-press or `#if DEBUG` menu item) that generates 6–8 synthetic captures using Core Graphics-drawn images (a fake receipt, a fake furniture listing, a fake article), 3 collections ("Receipts 2026", "ID Chair Project", "Tools for Thought references"), a few clips, and notes. This gives us something to demo and screenshot when real screenshots aren't handy. Also include a bundled instruction in README for importing real screenshots on device.

## 13. Open risks (flag, don't silently work around)

1. Share extension → app hand-off (URL scheme via responder chain) is fragile across iOS versions. Fallback is Inbox.
2. App Group + SwiftData store location requires correct signing/capabilities on a real device. If container creation fails, show a clear fatal error screen instead of silently falling back to a private store.
3. Source app/URL are rarely available from iOS; treat as optional metadata, never a promise.
4. Large screenshots (e.g., long scrolling captures) can exceed memory limits when decoded. Use ImageIO downsampling for display and thumbnails; only decode full-res for cropping/OCR.

## 14. Collection Map (desktop view, one-way export)

A collection can be exported as a single self-contained `.html` file ("Export map" in Collection Detail → share sheet → AirDrop/Files/Mail). Opened in any desktop browser, it shows the collection as a spatial map. This is the "hypertext" made visible.

- **Cards:** photos (image, title, membership reason), clips (cropped image, title, reason if filed), and notes (sticky notes). Collection notes sit in a strip above the board. Photos shown only because a filed clip came from them are marked "Source photo · not in this collection". All clips of every photo on the map are shown, filed or not.
- **Links (built-in only):** clip → its region on the source photo (the region is outlined on the photo, as in the Source Map), and note → the photo or clip it annotates (dashed). Hovering a card highlights everything linked to it.
- **Desktop interactions:** drag cards; pan and zoom; double-click or "New note" to add a note; drag a note's handle onto a photo/clip to attach it, or onto empty space to detach it; edit titles, reasons and note text inline; delete notes; auto layout; fit.
- **One-way:** nothing comes back to the phone. "Save" downloads an updated copy of the same file (layout, notes, edits) to reopen later. Work also autosaves to the browser's `localStorage` for that export.
- **Format:** `MapDocument` JSON (version 1) in `<script type="application/json" id="cp-data">`, base64 JPEGs in `id="cp-images"` (photos ≤1400 px, clips ≤600 px). No network, no third-party code. Built by `MapExporter` + `MapHTML` in core. The page is `Map/Resources/MapTemplate.html`.
