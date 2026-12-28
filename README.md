<img src="icon/logo.svg" width="128" alt="Focus Glow logo">

# Focus Glow

A small Mac app that keeps your current task and its timer in view, in a colorful island around the notch.

![The island, the task dialog, the reminders tab and a due reminder](docs/screenshot.png)

## What it does

- **Current task:** the task and its time left stay at the top of your screen. The text turns red when the time is up.
- **Plan:** line up to seven tasks with minutes for each. An unfinished task goes back to the plan with the time it had left.
- **Reminders:** set a task and a time. It rings once a minute, up to five times, and stays on screen until you answer it.
- **Log:** see the time you spent on each task per day, and copy it as text.
- **Themes:** Aurora, Ocean, Mint, Gold and Mono.
- **Screens:** with more than one display, choose which one the island sits on. If you unplug it, the island moves to another screen and comes back when you plug it in again.

The island shrinks to an icon while you use an app's menus, so it does not cover them.

## Install

You need macOS 14 or later and Apple's command line tools (`xcode-select --install`).

```sh
git clone https://github.com/asyncnavi/focus-glow.git
cd focus-glow
./build.sh install
```

This builds the app, puts it in `~/Applications` and opens it. It has been tested on one MacBook with a notch. On a display without a notch, the island is a pill in the middle of the menu bar.

## Use

| To do this | Do this |
|---|---|
| Open the dialog | Click the island |
| Add a task to the plan | Type it and press Return |
| Start a task right away | Type it and press ⌘ Return |
| Move the island to another screen | Open the dialog and pick one under **Show on** |
| Close the dialog | Press Esc, or click the island again |

## Your data

Everything stays on your Mac. The app makes no network requests. The log is in `~/Library/Application Support/Focus Glow/log.json`; the rest is in the app's preferences.

## Development

The app is plain Swift with no dependencies. `./build.sh` builds it into `build/`. To run the checks and save pictures of every screen to a folder:

```sh
mkdir -p /tmp/focus-glow
"build/Focus Glow.app/Contents/MacOS/FocusGlow" --check /tmp/focus-glow
```

## License

[MIT](LICENSE)
