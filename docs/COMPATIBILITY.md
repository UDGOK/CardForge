# Compatibility

## What works where

| | Mac only | iOS 27 or later | Earlier iOS |
| --- | --- | --- | --- |
| Design, 3D preview, export | Yes | | |
| Show connected iPhone | USB, macOS 14+ | Yes | Yes |
| Model and iOS version | Needs Xcode or `ideviceinfo` | Yes | Yes |
| Pass made in Wallet, with your design behind it | CardForge sends the picture, you add it by hand | Create a Pass | No |
| Pass you issue, full artwork | Needs Apple certificate | `posterGeneric` style | No |
| Pass you issue, artwork as a banner | Needs Apple certificate | | `storeCard` style |
| Event ticket, full artwork | Needs Apple certificate | `posterGeneric` style | No |
| Event ticket, classic look | Needs Apple certificate | | `eventTicket` style |
| Change payment or transit card artwork | No | No | No |

## Payment card artwork

Apple's PassKit documentation describes no way to replace the artwork of a payment card. [`PKPaymentPass`](https://developer.apple.com/documentation/passkit/pkpaymentpass) only offers an activation state, and [`PKPass`](https://developer.apple.com/documentation/passkit/pkpass) is read-only. We found no page that says so outright; this is a conclusion from what the documentation offers.

Projects such as AirCard change it with a security exploit. Its own documentation lists the iOS versions where that works and says a later beta fixes it. CardForge doesn't include or launch such a tool. Your card issuer may offer a choice of designs.

## Wallet passes

CardForge writes one file for both kinds of pass. iOS 27 uses the [poster style](https://developer.apple.com/documentation/walletpasses/creating-a-poster-generic-pass), where the design fills the pass. Earlier versions use the [store card](https://developer.apple.com/documentation/walletpasses/creating-a-store-card-pass), where it's a banner. Poster artwork is upright, so the design is turned on its side and trimmed evenly.

Wallet only opens pass files signed with an Apple-issued Pass Type ID certificate. Passes made on the iPhone with [Create a Pass](https://support.apple.com/guide/iphone/create-passes-el8l5r9jnhyv/ios) don't need one. Apple has no way for a Mac app to start that for you, so the last steps are done by hand.

## Event tickets

Each ticket holds two styles. iOS 27 shows the [poster style](https://developer.apple.com/documentation/walletpasses/creating-a-poster-generic-pass), which Apple says can carry an `eventTicket` fallback for earlier versions.

CardForge doesn't use Apple's separate poster *event* ticket. Apple says that style [isn't compatible with tickets that need a QR code or barcode](https://developer.apple.com/documentation/walletpasses/creating-an-event-pass-using-semantic-tags), and its contactless entry needs a special entitlement from Apple.

Wallet doesn't stop someone from sharing a ticket file. Each code should be accepted once.

## How each part has been checked

The tests run on macOS 26, on Apple silicon and on Intel. On macOS 15, an automated job installs the disk image and opens six screens. CardForge is built for macOS 14 too, but hasn't been run there.

| Area | Checked by automated tests | Still needs a person |
| --- | --- | --- |
| Artwork engine, library, storage, undo | Yes | |
| Import, export, 3D rendering | Yes, on a Mac | |
| Pass file and signature | Yes, with a test certificate, checked by `openssl` | Adding a pass signed by an Apple certificate to Wallet |
| Link cards | Web address checks, scanning the code, the link on the back | Adding one to Wallet, by hand or as a file |
| Ticket pictures | Every code scans back from the saved picture | Scanning one at a door |
| Event tickets | Content, unique codes, door list and signature | Adding one to Wallet and scanning it at a door |
| Poster style on iOS 27 | Structure only | How it looks on an iPhone |
| Sending a pass | No | AirDrop to an iPhone. Apple's guidelines mention email and the web, so email is the fallback |
| iPhone detection | Parsing, and that no phone is reported when none is attached | Connecting, trusting and unplugging a real iPhone |
