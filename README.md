# SoundHop

<img src="Resources/icon.png" width="128" alt="SoundHop icon">

Menu bar app for switching the Mac's sound output with a keyboard shortcut. Free and open source. Requires macOS 14 or later, on Apple silicon or Intel.

- Hold **⌥** and tap **Tab** to move through outputs, then let go to switch. The most recent output comes first, so a quick ⌥Tab flips between two.
- While it's open, you can also point at an output and click it.
- Add **⇧** to go backwards, or press **Esc** to cancel.
- In Settings, change the shortcut, give any output its own, or hide it from the switcher.

## Install

Download `SoundHop.zip` from the [latest release](https://github.com/crushjs-dev/SoundHop/releases/latest), unzip it and move the app to Applications. It isn't notarized, so the first time macOS blocks it, choose Open Anyway in System Settings › Privacy & Security.

Or build it yourself:

    ./build.sh install

This needs Xcode or its command line tools. Without `install`, the app is only built to `build/SoundHop.app`.

Installed in /Applications, it opens at login; turn that off in Settings.

## Updates

SoundHop checks this repository's latest release once a day and links to the download page. To publish one, commit your changes and run:

    ./release.sh 1.1 "What changed"

This needs the GitHub CLI (`gh`). Forks can build with `UPDATE_REPO=owner/repo` to use their own releases.

## Command line

    /Applications/SoundHop.app/Contents/MacOS/SoundHop --list
    /Applications/SoundHop.app/Contents/MacOS/SoundHop --next

## License

Free to use, change and share under the [MIT License](LICENSE).
