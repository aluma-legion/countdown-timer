# Countdown Timer

A visual countdown timer that lives on your desktop. Twist the dial, let go, and watch the red disappear.

[![Demo: dragging the timer, twisting the dial to set it, counting down to zero, and changing its size from the right-click menu](docs/countdown-timer-demo.gif)](docs/countdown-timer-demo.mp4)

[Watch the full-quality video](docs/countdown-timer-demo.mp4) (37 seconds, no sound)

## Using it

- **Start:** twist the dial to set up to 60 minutes, then let go. Red is the time remaining.
- **Change the time:** twist again, even while it's running.
- **Stop:** twist back to 0.
- **Move:** drag the blue case.
- **Options:** right-click to change the size, keep it above other windows, turn the sound off, or open it at login.

When time's up, the timer gives a gentle bounce and plays a short chime. It works offline and keeps your screen awake while it's counting.

You can also set it from the keyboard: the arrow keys change the time by 1 minute, Page Up and Page Down by 5, Home sets 0 and End sets 60.

## Getting it

### Mac

Needs macOS 14 or later, on an Apple or Intel Mac.

1. Download [Countdown-Timer-mac.zip](https://github.com/aluma-legion/countdown-timer/releases/latest/download/Countdown-Timer-mac.zip) and unzip it.
2. Drag **Countdown Timer** into your Applications folder and open it.
3. The first time, macOS says it can't verify the app, because it isn't signed with an Apple developer account. Close that message, go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

To build it yourself, you need Xcode or its command line tools:

```bash
./mac/build.sh
```

```bash
open "mac/build/Countdown Timer.app"
```

### Windows

Needs Windows 10 or 11.

1. Download [Countdown-Timer-windows.zip](https://github.com/aluma-legion/countdown-timer/releases/latest/download/Countdown-Timer-windows.zip) and extract it to a folder you'll keep.
2. Open **Countdown Timer**.
3. Windows may warn that it doesn't recognize the app, because it isn't signed. Click **More info**, then **Run anyway**.

When time's up, the Windows timer shakes. To get the gentle bounce instead, turn off **Shake When Time's Up** in the right-click menu.

To build it yourself, there's nothing to install, because the build uses the compiler that comes with Windows:

```powershell
powershell -ExecutionPolicy Bypass -File windows\build.ps1
& "windows\build\Countdown Timer.exe"
```

### Browser

Open `index.html`. The sound button is below the dial, and there's no right-click menu.

## How it's put together

| Path | What it is |
|---|---|
| `index.html` | The whole timer: dial, countdown and chime |
| `sw.js`, `manifest.webmanifest` | Let the web version be installed and work offline when it's hosted |
| `mac/` | A small desktop window around `index.html` |
| `windows/` | A native Windows version that draws its own dial, so changes to the dial in `index.html` need copying to `windows/main.cs` |
