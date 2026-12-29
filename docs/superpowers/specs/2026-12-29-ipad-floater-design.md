# iPad floating dial

**Why:** keep an eye on the time left while using other iPad apps, like the Mac widget does.

**Approaches**
- **Picture in Picture (picked):** stays above every app. It is a video, so the dial can't be twisted there.
- Small resizable app window: can be twisted, but other windows cover it.

**Design**
- The app shows the same page as the Mac app: twist to set, let go to start, mute.
- Leaving the app with the timer running floats the dial. A float button does it on demand.
- The floating window shows the dial on its light blue case. Pause holds the time; expand returns to the app.
- At zero the chime plays, even in another app, unless muted. The floating dial says "Time's up".
- If the floating window was closed, a notification says time's up. Permission is asked at the first start.
- The countdown survives iPadOS closing the app in the background.

**Left out:** size choices (pinch instead), open at login (iPad has none), twisting while floating (not allowed).

**How:** UIKit, iPadOS 17+, no dependencies. The app, not the page, owns the countdown, because
iPadOS suspends web pages in the background. `index.html` is shared unchanged.
