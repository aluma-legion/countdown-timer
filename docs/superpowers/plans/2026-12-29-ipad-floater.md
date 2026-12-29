# iPad floating dial: plan

**Spec:** ../specs/2026-12-29-ipad-floater-design.md

| File | Job |
|---|---|
| `ipad/App/Countdown.swift` | Time left, pause, resume, finish, saving. No UI. |
| `ipad/App/DialImage.swift` | Draws the dial for the floating window |
| `ipad/App/FloatingDial.swift` | Picture in Picture |
| `ipad/App/Alerts.swift` | Chime and notification |
| `ipad/App/App.swift` | App, screen, and the link with the page |
| `ipad/Countdown Timer.xcodeproj` | Xcode project |
| `ipad/tests/run.sh` | Tests that need only the command line tools |

- [x] Countdown, tested: pause holds the time, resume at zero stays stopped, finish, late finish, save and reload
- [x] Dial drawing, compared by eye with the page at several times
- [x] Page link, tested in a real web view: twist, mute, pause and finish go both ways
- [x] Picture in Picture, chime, notification: written and compiled; floating and notification not yet tried on iPadOS
- [ ] Xcode project: build and run in the iPad simulator (needs Xcode)
- [ ] On a real iPad: auto-float, chime while in another app, notification after closing the floating window
