<img src="docs/icon.png" width="96" alt="CardForge icon">

# CardForge

Design beautiful Wallet-style cards on your Mac. CardForge is a native, free and open-source app with 69 original designs, a layer editor, a 3D studio and support for signed Wallet passes.

![A brushed titanium card in the 3D Studio](docs/studio.jpg)

## What it can't do

**CardForge does not change the artwork of credit, debit or transit cards in Apple Wallet.** Apple offers no public way for an app to do that. Tools that do it rely on security exploits that alter protected files on the iPhone, and Apple closes those holes. CardForge doesn't use them.

What you can do is export the artwork, or put it on a Wallet pass of your own. [Compatibility](docs/COMPATIBILITY.md) has the details.

## Features

**Design Gallery.** 69 designs in ten collections: noir, metals, gold, carbon, stone, light, motorsport, engraved, ceramic and future. The app draws each one from a description of its material, so it stays sharp at any size. The designs are original and carry no issuer's or carmaker's marks.

![All 69 designs](docs/library.jpg)

**Create Your Own.** Start from any design, a bare material or your own picture.
- 20 materials, with controls for color, scale, relief, roughness and grain
- Text and monograms in any installed font
- 16 ornaments, such as guilloché rosettes, laurels, frames and contour lines
- Pictures in PNG, JPEG, HEIC or SVG: drop them on the card or choose a file
- Flat, embossed or engraved layers, in ink, foil or bare metal
- Gradients, blend modes, opacity and lighting
- Layers you can reorder, hide, lock and duplicate
- 200 steps of undo per session, automatic saving and no limit on the number of cards

**3D Studio.** Turn the card and watch light travel over real metal, relief and lacquer. View one card, a stack, or before and after. There is also an iPhone-style preview and a full-screen presentation. The previews are labeled as previews.

![A stack of cards in the 3D Studio](docs/studio-stack.jpg)

**Export.** PNG, HEIC, JPEG or TIFF at 1536 × 969, 3072 × 1938 or 3840 × 2423.

**Wallet passes.** CardForge sends your design to your iPhone, then you add it with [Create a Pass](https://support.apple.com/guide/iphone/create-passes-el8l5r9jnhyv/ios), which is part of Wallet in iOS 27. It's free and needs no developer account. If you have a Pass Type ID certificate, CardForge can sign finished pass files instead. Card numbers are refused.

**Link cards.** Paste a web address, pick a design, and make a Wallet card with a code that opens the link when someone scans it.
- With a certificate, the link is also on the back of the card, where you can tap it

![Making tickets for a made-up concert](docs/tickets.jpg)

**Event tickets.** Issue tickets for your own concerts and shows, for general admission or from a guest list with seats.
- Every ticket has its own unguessable code, as QR, PDF417, Aztec or Code 128
- Use a card design or your own poster as the artwork
- CardForge saves one file per ticket, plus a door list of every code as a spreadsheet
- Tickets are saved as pictures. With an Apple certificate, they're Wallet pass files
- CardForge doesn't sell, send or scan tickets. A copied ticket carries the same code, so mark codes off at the door

**Connected Device.** Shows an iPhone connected by USB, using macOS's own device registry. Model and iOS version come from Apple's `devicectl` (part of Xcode) or `ideviceinfo` if you have either. CardForge only reads from the phone.

**My Cards and Favorites.** Your cards are ordinary folders in `~/Library/Application Support/CardForge/Cards`. Deleting a card moves it to the Trash.

**Private.** No accounts, ads, tracking or network connections of its own.

## Requirements

macOS 14 or later, on Apple silicon or Intel. Tested on macOS 15 and 26, not yet on 14. Liquid Glass appears on macOS 26 and later; earlier versions use standard materials.

## Install and build

Download `CardForge.dmg` from the repository's Releases page. "Latest build" always holds the newest version of `main`.

See [INSTALL.md](INSTALL.md) and [BUILD.md](BUILD.md).

## How it's organized

| Folder | Contents |
| --- | --- |
| `CardForgeCore/` | Swift package without Apple UI frameworks: material engine, design library, storage, pass format, device parsing |
| `App/` | SwiftUI app: screens, SceneKit stage, import, export, signing, USB detection |
| `site/` | Download page, published by Vercel. Holds its own copy of `CardForge.dmg`, so replace that file for a new version |
| `AppTests/` | Tests for the app |
| `Tools/` | Scripts for the disk image, icon and screenshots |

There are no third-party dependencies. The code and the designs are under the [MIT License](LICENSE).

CardForge is not affiliated with Apple or any card issuer. Apple, Apple Wallet, iPhone and Mac are trademarks of Apple Inc.
