# Commonplace — Prompting Plan

How to build the MVP with Claude Code, one small verified step at a time. Companion to `design.md`.

## Working rules (apply to every phase)

1. **One phase per session/prompt.** Start each phase in a fresh context (`/clear`) so Claude Code re-reads `design.md` instead of drifting. Begin every prompt with: *"Read design.md first."*
2. **Plan, then build.** For phases 3 onward, start in plan mode (Shift+Tab) and ask for a short plan; approve it, then let it build.
3. **Commit after every green phase** (`git commit -m "Phase N: ..."`). If a phase goes badly, `git reset --hard` and re-prompt rather than patching a mess.
4. **Make it verify itself.** Each prompt ends with the exact commands that must pass: `swift test` (in `CommonplaceCore`) and `xcodebuild … build`. Ask it to run them and fix failures before reporting done.
5. **Paste real errors.** For build/runtime errors, paste the full message plus the file; don't paraphrase.
6. **Human-only steps** (marked 🧑) must be done in Xcode by one teammate. Claude Code can't do signing, capabilities, or on-device runs.
7. **Don't let scope creep in.** If Claude Code proposes a feature from the non-goals list, say no. Ask it to log judgment calls to `DECISIONS.md`.
8. **Split work across teammates by phase boundaries**, on separate branches, only after Phase 2 (when the core package API is stable).

Suggested `xcodebuild` command (adjust scheme/device name; ask Claude Code to put it in a `Makefile` or `build.sh` in Phase 0):
```
xcodebuild -scheme Commonplace -destination 'generic/platform=iOS' -allowProvisioningUpdates build
```
Use `-destination 'platform=iOS Simulator,name=iPhone 15'` for builds that don't need signing.

---

## Phase 0 — Project skeleton 🧑 (≈30–45 min, human)

Do this by hand in Xcode; it's the part AI is worst at (signing, capabilities, targets).

- [ ] New iOS App project "Commonplace", SwiftUI, SwiftData **off** (we configure it ourselves), min iOS 17.
- [ ] Add target: **Share Extension** named `CommonplaceShare`. Choose "Activate" when prompted for the scheme.
- [ ] Both targets → Signing & Capabilities → **App Groups** → add `group.<your-bundle-prefix>.commonplace`. Confirm both `.entitlements` files list it.
- [ ] File → New → Package… create local package `CommonplaceCore` (iOS 17 / macOS 14 platforms). Add it as a dependency of **both** targets.
- [ ] Register URL scheme `commonplace` on the app target (Info → URL Types).
- [ ] Set portrait-only on the app target.
- [ ] Build and run the empty app on your iPhone once to confirm signing works.
- [ ] Copy `design.md` and this plan into the repo root; `git init`; first commit.

---

## Phase 1 — Domain model + storage (core package)

**Prompt:**
> Read design.md first. In `CommonplaceCore`, implement sections 4 and 5: the SwiftData models (Capture, Clip, Collection, Note, CollectionItem, NormalizedRect), `SharedContainer`, `ImageStore`, and a `makeModelContainer(inMemory:)` factory that uses the App Group container (read the group ID from a single constant I can edit). Use explicit delete rules exactly as specified. Write unit tests for the delete cascades, the "exactly one of capture/clip/note per item" rule, and NormalizedRect clamping. No UI work in this phase. Run `swift test` and fix until green, then summarize any decisions in DECISIONS.md.

**Done when:** `swift test` green; models match design.md field-for-field.
**Watch for:** SwiftData `@Relationship` inverse mistakes; enums stored in models need `Codable`; macOS test runs need the in-memory container.

---

## Phase 2 — Services: import, OCR, clipping, ordering, search

**Prompt:**
> Read design.md first. Implement section 6 in `CommonplaceCore`: ImportService (saves immediately, OCR runs afterward in a detached task, plus `processPendingOCR()`), OCRService (Vision, accurate), ClipService (create clip, crop, OCR on crop), CollectionService/OrderingService, SearchService. Core must stay free of SwiftUI/UIKit; use CGImage/ImageIO. Write tests: ImportService returns before OCR completes; OCR recognizes text in a Core Graphics-generated test image; crop math incl. clamping and a helper that converts a drag rect in a letterboxed (aspect-fit) view to a NormalizedRect; move/reindex; duplicate-in-collection rejected; search is case/diacritic-insensitive across all four object types. Run `swift test`.

**Done when:** all service tests green on the Mac with no simulator.
**Checkpoint:** after this phase the logic is done; everything else is UI. Teammates can now branch.

---

## Phase 3 — App shell, import, Inbox

**Prompt (plan mode first):**
> Read design.md first. Build the app shell and §7.1, §7.3: a TabView (Inbox, Collections, Search — the latter two as placeholder screens), the model container injected in `CommonplaceApp` (fail loudly if the App Group container can't be created), `PhotosPicker` import with multi-select, an Inbox thumbnail grid of captures with no collection membership, delete via context menu, an empty state, and the `processPendingOCR()` call on launch and scene-active. Include `#Preview`s with an in-memory seeded container. Then build for the simulator and fix errors.

**🧑 Verify on iPhone:** import 3 screenshots → they appear instantly; OCR finishes in the background (add a temporary debug label showing `ocrStatus`, remove later).

---

## Phase 4 — Collections, items, ordering

**Prompt:**
> Read design.md first. Implement §7.4: the Collections list (create/rename/delete), Collection Detail with the ordered list of items (capture, clip, standalone note cards), edit mode with drag-to-reorder and remove-from-collection, "Add existing" picker sheet, "New note", per-item "reason" editing, and "Add to collection…" from Inbox items (which should make them leave the Inbox). Use the services from core for all mutations. Previews with seed data. Build and fix.

**🧑 Verify:** same capture in two collections with different reasons; reorder survives an app relaunch; deleting a collection leaves its captures intact (they return to Inbox only if they're in no other collection).

---

## Phase 5 — Capture Detail + Clip Editor + Clip Detail

This is the hardest UI phase. Split it into two prompts.

**Prompt 5a (Capture Detail):**
> Read design.md first. Implement §7.5 Capture Detail without clips yet: image, editable title, notes list with add/edit/delete, collection chips with add/remove, collapsed selectable OCR text, metadata section, and `lastOpenedAt` update. Navigation from Inbox and Collection Detail. Build and fix.

**Prompt 5b (Clips):**
> Read design.md first. Implement §7.6 and §7.7. The Clip Editor must let the user draw, move, and resize a rectangle over an aspect-fit image, dim the outside, and convert to a NormalizedRect using the tested letterbox helper from core (do not re-implement the math in the view). On save, create the clip via ClipService, return to Capture Detail. Add a clips strip to Capture Detail and the Clip Detail screen with "View in source". Multiple clips per capture must work. Build and fix.

**🧑 Verify on iPhone:** clip the price from a listing, then the legs from the same image; confirm each clip's OCR text is the region only; clips can be added to collections.
**Watch for:** coordinate bugs from letterboxing and EXIF orientation. If a clip is offset, give Claude Code a screenshot plus the numbers and ask it to add a failing test first.

---

## Phase 6 — Source Map

**Prompt:**
> Read design.md first. Implement the Source Map from §7.5: overlay rounded translucent rectangles on the Capture Detail image for every clip, positioned from the normalized rect scaled to the displayed image frame (reuse the same geometry helper). Tapping a box opens its Clip Detail; "View in source" from a clip opens the capture with that clip's box highlighted. Add a toggle to show/hide the overlay. Build and fix.

**Done when:** boxes line up exactly with the clipped regions at different screen sizes and after rotating through light/dark mode.

---

## Phase 7 — Search

**Prompt:**
> Read design.md first. Implement §7.8 using SearchService: a Search tab with a live text field, results grouped into Captures, Clips, Notes, Collections, thumbnails/snippets, tap-through to detail screens, empty and no-results states. Debounce input slightly. Build and fix.

**🧑 Verify:** search a price or product name that only appears inside a screenshot image; find a clip by its OCR text; find a note and a collection by name.

---

## Phase 8 — Share Extension

Highest-risk phase. Go in small steps and test on the real phone each time.

**Prompt 8a (save from share sheet):**
> Read design.md first, especially §8. Implement `ShareViewController` (UIKit host + UIHostingController) and `ShareView`. Step 1 only: extract a single image from the NSItemProvider, save it immediately with ImportService into the App Group store, extract an accompanying URL if present, and show a minimal "Saved ✓ — Done" view. Make sure memory stays low (no full-resolution decode for previews). Do not run OCR in the extension. Build both targets and fix.

**🧑 Verify:** Photos → Share → Commonplace → open the app → the capture is in Inbox and OCR completes after launch.

**Prompt 8b (post-save actions):**
> Read design.md first. Extend ShareView to the §7.2 sheet: collection multi-select chips with "New collection", inline note field, and Done. Persist changes via short-lived ModelContexts and save before dismissing. Build and fix.

**Prompt 8c (Lift hand-off):**
> Read design.md first. Add the "Lift a detail" button in the extension: set `wantsClipOnOpen` on the capture, dismiss, and try to open `commonplace://capture/<uuid>?action=lift` using the UIResponder-chain workaround. In the app, handle `.onOpenURL`, navigate to that capture, and present the Clip Editor. If the open fails, leave the capture in Inbox — and when the user later opens that capture, present the Clip Editor once if `wantsClipOnOpen` is set, then clear it. Log this fragile area in DECISIONS.md. Build and fix.

**🧑 Verify on iPhone** (extensions don't run reliably in the simulator): the Lift button opens the app on the right capture. If the hand-off won't work on your iOS version, accept the fallback and note it in the report.

---

## Phase 9 — Polish, seed data, README

**Prompt:**
> Read design.md first. (1) Add the debug `SeedData` helper from §12 with its entry point. (2) Add empty states and basic haptics on save. (3) Add `accessibilityLabel`s to icon-only buttons. (4) Remove debug labels and prints. (5) Write a README with build/run steps (including App Group setup), a feature list mapped to the proposal's core features, known limitations, and a demo script. (6) Review the code against §11 (force-unwraps, file size, warnings) and fix what you find. Run all tests and a full build.

**Done when:** you can run the demo script end-to-end on a clean install.

---

## Phase 10 — Review pass (optional, 20 min)

> Read design.md first. Act as a code reviewer, not an author. Read the whole repo and list (do not fix yet) the top 10 bugs or risks: crashes, data-loss paths, coordinate bugs, concurrency problems between app and extension, anything that violates design.md. Rank them by how likely they are to appear in a live demo.

Then fix the top few in separate small prompts.

---

## Demo checklist (map to the proposal's core features)

| Proposal feature | Where to show it |
|---|---|
| Photo import | Phase 3: PhotosPicker |
| iOS share sheet | Phase 8: Photos → Share → Commonplace |
| Inbox / "Unorganized" default | Phase 3 |
| Collections + manual ordering | Phase 4 |
| Automatic metadata | Capture Detail metadata section |
| On-device OCR + basic search | Phase 7 (search text inside an image) |
| Manual rectangular clipping, multiple clips | Phase 5 |
| Notes on any object, "why it belongs" | Phases 4–5 |
| Source Map + backlinks | Phase 6 / "View in source" |

## If you're running out of time

Cut in this order: (1) Lift hand-off from the extension (keep plain share-sheet saving), (2) Source Map highlight/toggle, (3) standalone notes in collections, (4) search grouping polish. Don't cut OCR, clips, or collections: they carry the project's argument.

## Prompting tips specific to this project

- When something visual is wrong (clip offset, overlay misaligned), give Claude Code a screenshot, the device model, and the expected vs. actual coordinates. Ask for a failing test first.
- If Claude Code starts rewriting several files at once for a small bug, stop it and say: *"Smallest possible fix; touch only the file that's wrong."*
- Keep `design.md` as the source of truth: if you change a decision, edit the file first, then prompt.
