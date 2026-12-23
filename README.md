# CloudLater

CloudLater is a macOS menu bar app that clicks **Later** on one recurring iCloud sign-in alert.

> This Mac can’t connect to iCloud because of a problem with “…”
> Open Apple Account settings to fix this problem.

The alert may flash or briefly take focus before it closes. CloudLater leaves your Apple Account settings alone. If iCloud sync is broken, it stays broken until you fix the account.

## Build and run

You need macOS 13 or newer, an English-language system, and the Xcode Command Line Tools. If you need the tools, run `xcode-select --install` and wait for installation to finish.

```sh
git clone https://github.com/ocblank/CloudLater.git
cd CloudLater
bash build.sh
```

The [build script](build.sh) compiles the [Swift source](CloudLater.swift) for your Mac, signs the app locally, verifies the signature, and runs the matching tests. It creates `CloudLater.app` in the project folder.

1. Move the app to Applications and open it.
2. Go to **System Settings → Privacy & Security → Accessibility** and enable CloudLater. If needed, quit and reopen the app.
3. Click the cloud with a slash in the menu bar to see the dismissal count, pause, or quit.

To start it automatically, add CloudLater to **Open at Login** under **System Settings → General → Login Items**. On some macOS versions this pane is called **Login Items & Extensions**.

## What the app can see

Accessibility permission gives apps broad control over your Mac. Review the source before granting it. CloudLater checks windows from a short list of system processes. Within a single window, it looks for the iCloud error text, the instruction to open Apple Account settings, and both the **Apple Account Settings…** and **Later** buttons. It presses **Later** only when there is exactly one such button. The rule applies to any email address.

CloudLater listens for new windows and checks once a second as a fallback. It keeps a count in memory for the current session. It has no network calls, telemetry, or log files.

## Testing and limitations

To rerun the text and button matching tests without requesting Accessibility permission, run this before moving the app from the build folder.

```sh
./CloudLater.app/Contents/MacOS/CloudLater --test
```

The tests include similar FaceTime, iMessage, and Apple Account alerts that should stay open. The live iCloud alert has not been verified end to end. Changes to the wording, the process displaying the alert, or the controls macOS exposes to Accessibility may prevent dismissal.

If you report a missed alert, include your macOS version, system language, button labels, and whether the dismissal count changed. Redact your email address and other personal details.

## Uninstall

Quit CloudLater from the menu bar, remove its login item if you added one, revoke Accessibility access, and delete the app.
