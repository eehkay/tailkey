# Tailkey

A small Mac app for controlling machines that run [TailRemote](https://github.com/LewisOrton/tailremote), with one addition: **Capture Input**, which sends shortcuts like ⌘Space, ⌘Tab and ⌘1 to the remote machine instead of your Mac.

TailRemote's viewer is a web page, and macOS acts on those shortcuts before a page can see them. Tailkey catches them first.

This is a personal project and is not affiliated with TailRemote.

![Tailkey capturing shortcuts for a connected machine](docs/screenshot.png)

## Before you install

Tailkey intercepts your keyboard, so you should know what it does with it:

- It needs macOS's Accessibility permission, the one that lets an app catch shortcuts before the system does.
- It listens only while Capture Input is on and a remote screen is focused.
- Captured keys go only to the TailRemote page you connected to. Nothing is saved, logged or sent anywhere else.
- The code that does this is short: `Sources/Capture.swift`.

## What you need

- **On the Mac you type on:** Tailkey, macOS 14 or later, and Tailscale.
- **On the machine you control:** TailRemote, unchanged, on the same Tailscale network.

## Install

There's no ready-made download yet, so you build it yourself. You need Xcode or its command line tools.

```sh
git clone https://github.com/eehkay/tailkey.git
cd tailkey
./build.sh --install
```

This puts the app in `~/Applications`, the Applications folder inside your home folder. Quit Tailkey before reinstalling, then open it again.

Without an Apple signing certificate, macOS treats each build as a new app, so you may need to allow Accessibility again after rebuilding. A free one from Xcode avoids that.

## Use

1. Open Tailkey and click **Connect** next to a device.
2. The first time, click **Grant** and allow Accessibility. **Capture Input** is on whenever the app starts.
3. Click the remote screen. The status changes to **Capturing**.

Press **⌃⌥⌘Esc** at any time to get your keyboard back. Capture then stays off until you turn it on again or reopen the app.

Capture only applies while the remote window is in front, and it pauses while you type in one of TailRemote's own text boxes. Switching to another app returns your shortcuts to the Mac.

## Share this Mac

The **Share This Mac** card manages TailRemote on the Mac you're sitting at, so other devices can control it. You don't need it to control other machines.

- The switch starts and stops TailRemote.
- **Copy link** copies this Mac's address, and the card shows how many devices are viewing.
- **Grant** opens the right page in System Settings, where you turn on TailRemote. It needs Screen Recording and Accessibility. macOS doesn't let Tailkey approve these for it.
- **Open TailRemote** is for everything else, such as remote unlock.

If a device is connected, Tailkey asks before it stops sharing or updates TailRemote.

Turning sharing off lasts until TailRemote starts again. If TailRemote is set to launch at login, that's your next login.

## What isn't captured

- **⌘C, ⌘X and ⌘V** go through TailRemote's own clipboard handling.
- **Normal typing** goes to the remote page the usual way.
- **Fn/Globe, media keys and the power button** stay on your Mac.

The app briefly shows the last shortcut it sent. It never shows typing, and it doesn't save or log keys.

## How it works

- `Peers.swift` asks Tailscale for online machines and keeps the ones that answer as TailRemote hosts on port 7443.
- `Viewer.swift` opens a machine's own TailRemote page in a window and delivers captured keys to it.
- `Capture.swift` intercepts the keyboard, only while capture is on and a remote screen is focused.
- `KeyCodes.swift` translates Mac key codes into the names web pages use.
- `Host.swift` runs TailRemote on this Mac through its command line tool.
- `Machines.swift` and `Components.swift` are the interface.

Keys are delivered inside the page on purpose. An earlier version passed them to a Chrome window, and they never reached the remote machine.

## Test

```sh
./test.sh          # key handling
./test.sh --live   # also lists the TailRemote machines it can find
./snapshots.sh     # draws every screen to build/states-light.png and build/states-dark.png
```

## If shortcuts stop working

- **⌘ acts like Ctrl on the remote machine:** TailRemote's **Swap Ctrl / Cmd** is on. Tailkey says so in the window's title bar. To turn it off, click **Stream** in TailRemote's toolbar and open **Advanced & diagnostics**.
- **After a rebuild or macOS update:** turn Tailkey off and on in System Settings → Privacy & Security → Accessibility.
- **After a TailRemote update:** the app relies on the page having an element with the id `stage` that accepts keyboard events. If that changed, update the script in `Viewer.swift`.

## License

[MIT](LICENSE). TailRemote is a separate project with its own license, and none of its code is included here.
