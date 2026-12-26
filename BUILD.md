# Building CardForge

You need macOS with Xcode 26 or later. There is nothing else to install and no account is required.

## In Xcode

Open `CardForge.xcodeproj` and press Run. The project signs for local use, so you don't need to choose a team. Debug builds draw cards slowly. To judge speed, set Run to Release in Product > Scheme > Edit Scheme.

## From the command line

Release build for Apple silicon and Intel:

```bash
xcodebuild build -project CardForge.xcodeproj -scheme CardForge -configuration Release -destination 'generic/platform=macOS' -derivedDataPath build
```

Disk image:

```bash
Tools/make-dmg.sh build/Build/Products/Release/CardForge.app CardForge.dmg
```

Tests:

```bash
swift test --package-path CardForgeCore -Xswiftc -O
```

```bash
xcodebuild test -project CardForge.xcodeproj -scheme CardForge -configuration Release -destination 'platform=macOS' ENABLE_TESTABILITY=YES ONLY_ACTIVE_ARCH=YES
```

Artwork library as PNG files:

```bash
swift run -c release --package-path CardForgeCore cardforge-render "$PWD/Artwork" --width 1536
```

`CardForgeCore` also builds and tests on Linux with Swift 6. There the renderer writes PPM files.

## Continuous integration

`.github/workflows/build.yml` runs the tests on Apple silicon and Intel, builds the universal app, disk image and artwork library, and photographs each screen. Results are attached to each run. Pushing a tag such as `v1.0.0` publishes a release.

## Distributing a notarized app

Sign with a Developer ID certificate, then submit the disk image with `xcrun notarytool`. Both need a paid Apple Developer account.

## Rebuilding the icon

`Tools/make-icon.py` composes the icon from three rendered designs and needs Pillow and NumPy. The finished icon is in the repository, so a normal build doesn't need this.
