# Commonplace

Commonplace is an iOS application for saving screenshots, organizing, and creating connections between them. It is also a proof of concept built for CSCI 1377 (Tools for Thought) final project. Its hypertext idea is that one screenshot can live in many collections and connect to many notes and clips.

## Features

- **Capture:** import screenshots from Photos, or share an image or webpage from another app.
- **Collect:** put a capture in any number of collections, each with its own reason for being there. Unfiled captures stay in the Inbox.
- **Clip:** select a region of a screenshot to save as a clip. Each clip links back to its place in the source.
- **Search:** find captures, clips, notes, and collections, including by the text inside images.
- **Export a map:** turn a collection into a single HTML file, then open it in a desktop browser to rearrange and annotate it. Changes there don't sync back to the phone.

## Getting started

You'll need a Mac with Xcode. The app runs on iOS 17 or later, and was last built with Xcode 27.1.

1. Open `Commonplace.xcodeproj`.
2. Select the `Commonplace` scheme and an iPhone simulator.
3. Press Run.

To run on your own iPhone, choose your team under Signing & Capabilities for both the `Commonplace` and `CommonplaceShare` targets. If you can't use the existing bundle IDs, change them and the App Group in `project.yml`, and update `AppConfig.appGroupID` in `CommonplaceCore` to match.

## Commands

| Command | What it does |
| --- | --- |
| `make test` | Runs the core tests on your Mac |
| `make build-sim` | Builds for the iPhone 17 simulator (use `SIM="iPhone Air"` to pick another) |
| `make build-device` | Builds for a physical iPhone (requires signing) |
| `make project` | Regenerates the Xcode project from `project.yml` (requires [XcodeGen](https://github.com/yonaskolb/XcodeGen)) |

`make project` can overwrite settings changed in Xcode, so review the diff after running it.

## Project structure

- `Commonplace/`: the SwiftUI app
- `CommonplaceShare/`: the share extension
- `CommonplaceCore/`: shared models, storage, text recognition, search, and map export, with tests

The app uses SwiftData and Apple's Vision framework, with no third-party dependencies.

See [design.md](design.md) for the original design.
