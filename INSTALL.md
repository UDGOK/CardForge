# Installing CardForge

1. Open `CardForge.dmg` and drag CardForge to Applications.
2. Open CardForge. macOS says it can't verify the developer.
3. Open System Settings > Privacy & Security, scroll to Security and click **Open Anyway**. You only do this once.

Step 3 is needed because the app isn't notarized: Apple only notarizes apps from paid developer accounts. If you'd rather not allow it, [build the app yourself](BUILD.md).

## Showing your iPhone's model and iOS version

A USB cable is enough for CardForge to see the phone. For the details, install one of these:

- Xcode, free from the App Store. Open it once so it finishes setting up.
- `ideviceinfo`, with `brew install libimobiledevice`

Then unlock the iPhone and tap Trust.

## Adding a card to Wallet

This is free and needs an iPhone with iOS 27 or later.

1. Choose Make Pass or Tickets on any card, then Link Card or Membership.
2. Click Send to iPhone and accept the picture.
3. In Wallet, tap the Add button, then Create a Pass. Point the camera at the code CardForge shows, or choose Create Pass Manually.
4. Tap Edit Pass, then the paint palette, and choose your picture as the background.

Apple's guide: [Create passes in Wallet on iPhone](https://support.apple.com/guide/iphone/create-passes-el8l5r9jnhyv/ios).

## Tickets for a show

1. Choose Event Tickets, then fill in the event, venue and times.
2. Enter a number of tickets, or paste a guest list with one `Name, Seat` per line.
3. Click Make Tickets and pick a folder. CardForge makes a new folder with a picture per ticket and `Door List.csv`.
4. Send each guest their own picture.
5. Before selling tickets, scan one with the scanner you'll use at the door.

## Signing passes (optional)

With a paid Apple Developer account, CardForge can make finished `.pkpass` files that open straight in Wallet.

1. In your developer account, create a Pass Type ID and a certificate for it.
2. Download the certificate and open it, so it's added to your keychain next to its private key.
3. If CardForge says Apple's intermediate certificate is missing, download the WWDR certificate from [Apple's certificate authority page](https://www.apple.com/certificateauthority/) and open it.
4. Open Make Pass or Tickets again. A Signing section appears, and tickets are saved as pass files.
