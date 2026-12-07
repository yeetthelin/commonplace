# Collection Map: export a collection to a desktop map (one-way)

## Context
Commonplace's argument is "hypertext": one screenshot links to many clips, notes and collections. On a phone screen those links are spread across separate screens. The goal is a desktop view of one collection as a spatial map. Photos, clips and notes are cards, the existing links are drawn as lines, and you can move cards around, write notes and attach them to cards. This is the demo centerpiece, and it goes before Phase 9.

Decisions made with the user:
- **Desktop = a single exported `.html` file** opened in any browser. There's no Mac target, no sync and no third-party code.
- **One-way.** The phone exports and the desktop works on its own copy. Nothing comes back to the phone. "Save" on the desktop downloads an updated copy of the file (positions, new notes, edits), so the work can be reopened later.
- **Links = built-in ones only:** clip → its region on the source photo, and note → the photo, clip or collection it annotates. "Add a connection" on the desktop means attaching a note to a card, or leaving it unattached as a standalone note. There's no new Link model.
- **Clips shown:** all clips of every photo in the collection, whether or not the clip is filed there.

This reverses part of the design.md §10 non-goal ("freeform canvas or desktop companion", "export"), so update design.md (new §14 "Collection Map", narrowed non-goal line: no sync, no round-trip, no free links) and log it in DECISIONS.md.

## File format (core, testable on macOS)
New folder `CommonplaceCore/Sources/CommonplaceCore/Map/`.
- `MapDocument.swift` is a `Codable` struct, `version: 1`, containing:
  - `collection {id, name, exportedAt}`
  - `photos [{id, title, reason, width, height, imageKey}]`
  - `clips [{id, captureID, rect, title, reason?, imageKey}]`
  - `notes [{id, body, parent: {kind: capture|clip|collection|standalone, id?}, reason?}]`
  - `positions [nodeID: {x, y}]`, empty on export; the desktop fills it
- In the HTML: `<script type="application/json" id="cp-data">`, plus a separate `<script id="cp-images">` that holds base64 JPEGs by key. Escape `<` as `<` in the JSON so note text can't close the script tag.
- `MapHTML.swift` fills the template: `render(document:images:) -> String`. Add `extractDocument(fromHTML:)` for tests only, to check the embedded data round-trips.
- `Resources/MapTemplate.html` holds the CSS and JS inline, with placeholder tokens. Add `resources: [.copy("Map/Resources/MapTemplate.html")]` to the target in `CommonplaceCore/Package.swift` and load it with `Bundle.module`.

## Export (core)
`MapExporter.swift`, `@MainActor`, built from `ImageStore` + `ClipService` (both existing):
- Walk `OrderingService.orderedItems(in:)` (`Services/OrderingService.swift`). Use the captures and clips that are items, plus every clip of each member capture (`capture.clips`). Notes come from items of kind `.note`, the notes on member captures and clips, and `collection.notes`. Each item's `reason` goes on its card.
- Images:
  - Photos: `imageStore.loadImage(filename:maxPixelSize: 1400)`.
  - Clips: `clipService.cropImage(capture:rect:)` (already in `ClipService.swift`), downsampled to ≤600 px.
  - Encode each as JPEG at quality 0.8 with ImageIO, one at a time, so memory stays bounded.
- Returns the HTML `Data`. The app writes it to a temp file named `<Collection name>.commonplace.html`.

## Desktop map (`MapTemplate.html`, vanilla JS, works offline)
- A pannable and zoomable board. Cards are absolutely positioned divs, and links are drawn on an SVG layer under them.
- **Photo card:** image, title, and the item's reason as a caption. Clip regions are outlined on the image, the way the phone's Source Map does it.
- **Clip card:** the cropped image plus its title. The line starts at the clip's region on the photo, not the photo's center.
- **Note card:** sticky-note style, with a dashed line to the card it's attached to. Collection notes sit in a header strip.
- **Auto layout** when there are no saved positions: photos in a grid, clips fanned beside their photo, notes under the card they annotate, standalone notes in a column.
- **Interactions:**
  - drag cards; pan by dragging the background; zoom with the wheel or a pinch
  - double-click the background to create a new note
  - drag a note's link handle onto a photo or clip card to attach it; drop it on empty space to detach it
  - edit note text, reasons and titles inline
  - delete notes
- **Save:** downloads the page with `cp-data` updated (positions, notes, edits), so the same file reopens where you left off. Work also autosaves to `localStorage`, keyed by collection id + `exportedAt`, so a tab reload doesn't lose it.
- A small legend. The header shows the export date and a note: "Edits here stay in this file."

## App wiring
- **Collection detail** (`CollectionContents` in `Commonplace/Views/Collections/CollectionsView.swift`, already 258 lines, so put the new code in a new `CollectionMapExport.swift`). Add an **Export map** toolbar item that builds the file behind a progress view, then shows the share sheet (AirDrop, Files, Mail).
- No changes to `project.yml`, document types or URL handling.

## Suggested build order (one prompt each, per PROMPTING_PLAN)
1. **11a, core + button:** `MapDocument`, `MapHTML`, `MapExporter`, a minimal template (static cards and lines), the Export button, and tests.
2. **11b, the map:** the full interactions in `MapTemplate.html`, auto layout, Save and autosave. Check it in the browser pane against a file exported by a test.

## Verification
- Run `cd CommonplaceCore && swift test`, with new tests for:
  - the HTML round-trip of the embedded data, including a note containing `</script>`
  - the export including all clips of member photos (filed or not), the reasons on their items, the note parents (capture, clip, collection, standalone), and one image per photo and clip
  - an empty collection still exporting
- Run `make build-sim` and `make build-device`, with no new warnings.
- **Map behaviour:** write a sample export from a test fixture to the scratchpad, open it in the built-in browser pane, and check:
  - the lines from clips land on their regions
  - dragging, pan and zoom work
  - a new note can be attached and detached
  - Save downloads a file that reopens with the same layout
  - reloading keeps the autosaved work
- **Simulator:** seed a collection, Export map, and confirm the share sheet shows a `.commonplace.html` file.
- **On the iPhone (🧑):** export → AirDrop to a Mac → open it in Safari and Chrome.
- **Docs:** update design.md (§14 plus §10) and DECISIONS.md (file format, one-way, all clips of member photos).
