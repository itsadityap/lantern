<img src="docs/logo.png" alt="Lantern logo" width="128">

# Lantern

A small native macOS app that shows where disk space hides: app data in `~/Library/Application Support`, buried
caches, `node_modules`, package manager stores, wallpaper videos and more. Biggest first, and you can open any folder.

![Results: what can be cleared, in four cards](docs/results.png)

| | |
|---|---|
| ![Start screen with the Scan button](docs/start.png) | ![App data: what each app keeps](docs/app-data.png) |
| ![Developer: package caches and build folders](docs/developer.png) | ![Space map: folders as bubbles](docs/space-map.png) |

<sub>Screenshots use sample data.</sub>

- **Overview** scans, adds up what can be cleared, and clears what you tick.
- **App data** shows what each app keeps in Application Support.
- **Caches** and **Developer** list every item behind the totals.
- **Space map** draws folders as bubbles sized by the space they use.
- **More places** covers Downloads, Homebrew, Ollama and other spots.

In lists, click a row to tick it, ⇧-click to give a range the same tick, ⌘⇧-click to add a range, and press ⌘⌫ to clear.

Each item has a label:

- **Rebuildable**: apps or tools can recreate or download it again.
- **Look first**: may hold your real data, so check before removing anything.
- **View only**: Lantern shows the size but won't remove it (marked with a lock). The description says what to use instead.

Items only ever go to the Trash, after you confirm. Lantern refuses anything outside its listed spots and Apple's own
data. Space is freed when you empty the Trash. The only network use is checking GitHub for updates.

## Install

Requires macOS 14 or later (Apple Silicon or Intel).

**Download:** get `Lantern-x.y.z.zip` from the [latest release](https://github.com/itsadityap/lantern/releases/latest),
unzip it and move Lantern to **Applications**. Lantern isn't notarized by Apple, so macOS blocks the first launch: open
**System Settings → Privacy & Security** and click **Open Anyway**.

**Or with the [GitHub CLI](https://cli.github.com)**, logged in, which skips that step. Quit Lantern first if it's running.

```sh
gh release download --repo itsadityap/lantern --pattern 'Lantern-*.zip' --clobber -O /tmp/Lantern.zip \
  && rm -rf /Applications/Lantern.app \
  && ditto -x -k /tmp/Lantern.zip /Applications \
  && open /Applications/Lantern.app
```

### Updates

Lantern checks for a new release when it starts and every 6 hours (or choose **Lantern → Check for Updates…**).
When one is out, an **Update to x.y.z** button appears in the toolbar. It downloads the release from GitHub
(using `gh` only if the direct download fails), checks its signature, bundle ID and version, replaces the app and reopens it. If a check fails, your current version stays.

For complete sizes, allow Lantern under **Privacy & Security → Full Disk Access**. You may need to do this again after an update.

## Good to know

- Spots can overlap, so don't add the sizes up.
- Files shared between folders (APFS clones, hard links) can free less space than shown.
- Project build folders are only searched for in `~/Developer`. The list of spots is in `Sources/Lantern/Spots.swift`.

## Build

```sh
./build.sh                   # universal build/Lantern.app, runs the self-test
swift scripts/icon.swift     # redraws AppIcon.icns
build/Lantern.app/Contents/MacOS/Lantern --scan   # sizes in the terminal, read-only
```

## Release

```sh
VERSION=x.y.z ./build.sh     # after committing
git tag -a vx.y.z -m "Lantern x.y.z" && git push origin main vx.y.z
gh release create vx.y.z dist/Lantern-x.y.z.zip dist/Lantern-x.y.z.zip.sha256 --title "Lantern x.y.z" --notes "..."
```

Keep the asset name `Lantern-<version>.zip` and don't mark it as a pre-release: the updater relies on both.
Anyone who can publish a release here can ship an update, so keep release access tight.
