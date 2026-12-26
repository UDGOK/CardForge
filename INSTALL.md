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

## Making Wallet passes

This part needs a paid Apple Developer account.

1. In your developer account, create a Pass Type ID and a certificate for it.
2. Download the certificate and open it, so it's added to your keychain next to its private key.
3. If CardForge says Apple's intermediate certificate is missing, download the WWDR certificate from [Apple's certificate authority page](https://www.apple.com/certificateauthority/) and open it.
4. Choose Make Wallet Pass on any card.

## Uninstalling

Drag CardForge to the Trash. Your cards are in `~/Library/Application Support/CardForge`.
