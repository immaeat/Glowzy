# How motion is synchronized

A garland has to follow a window that belongs to another app, or a Dock that slides in and out. macOS has no public API
that attaches a panel to someone else's window, so Glowzy reads the geometry on every display frame and moves its own
panels. This document explains the choices behind that path and what not to break.

## Reading geometry

- `NSScreen.displayLink(target:selector:)` starts a read at the rate of the fastest connected display, in the `.common`
  run loop mode. A `Timer` is not in phase with the display and adds latency.
- After a second without changes the display link slows down to 30 frames per second. A mouse press, a drag or any
  change on the desktop brings the full rate back.
- The WindowServer request runs in a separate actor. On the main thread it waits for the app's own Core Animation
  transaction to finish. The main thread applies the answer as soon as it arrives.
- The list of running applications is read off the main thread, when an application changes and every 10 seconds. It
  takes tens of milliseconds and would drop frames.
- Only one request runs at a time, so stale coordinates never queue up.
- Accessibility finds standard windows independently of the per-frame path, because a query can block on another app.
  Movement does not start a new discovery.

## Applying geometry

- `currentSnapshot` is not observed by SwiftUI and goes straight to the renderer. The observed `snapshot` changes only
  when the settings window needs it, and at most five times a second. Otherwise SwiftUI would lay out the form on every
  frame of a drag.
- The per-frame path never calls `CATransaction.flush()`: it forces that layout and dominated the profile.
- AppKit rounds panel sizes. The panel frame is therefore integral and keeps its size while it moves, also across a
  screen edge. Only the origin changes. `constrainFrameRect` is overridden so that a panel can leave the screen.
- While the mouse button is pressed, `WindowMotion` places a garland about 10 ms ahead of its window to make up for the
  delay of the read. The lead is at most 20 points and disappears when the window stops, turns or changes size.
- Hidden panels are kept for a short time, and bulbs keep their motion when geometry changes.
- Decorative twinkling runs at 20 frames per second, or 15 in Low Power Mode. A strand that is pushed or carried is
  drawn at the rate of its display.
  Almost all of the cost is in presenting a frame, whatever it contains, so fewer frames matter more than fewer nodes.
- An uncovered strand is drawn without a mask, which saves a rendering pass.

## The Dock

The Dock may own a transparent window that covers the whole display. It shows whether the Dock is visible, but not where
it is. The position then comes from an inner Accessibility element, read by its own actor so that it never delays
windows. Where the Dock has a compact window, its WindowServer frame is used.

## Covering windows

Overlays float above normal windows, so windows in front of a target are cut out by hand. Only normal application
windows, including the settings window of Glowzy, are used as masks and as full-screen candidates. Transparent system
windows, such as the app switcher and the screenshot tool, would otherwise hide every decoration. WindowServer composes
everything above the overlay level itself.

## Limits

A display link synchronizes Glowzy with the display. It does not create a shared transaction with another app, so a
garland can still trail a fast window by a frame or two, or briefly run ahead when a drag stops. `addChildWindow` accepts only an `NSWindow`, not a foreign window
number. [JankyBorders](https://github.com/FelixKratz/JankyBorders) uses undocumented SkyLight notifications and
transactions; Glowzy stays with public APIs.

[MotionSynchronizationTests](../GlowzyTests/MotionSynchronizationTests.swift) cover panel movement across screen edges,
the Dock paths, update limits and a read on a real display link.

## References

- [What's new in AppKit: display links](https://developer.apple.com/videos/play/wwdc2023/10054/)
- [NSScreen.displayLink](https://developer.apple.com/documentation/appkit/nsscreen/displaylink(target:selector:))
- [NSWindow.addChildWindow](https://developer.apple.com/documentation/appkit/nswindow/addchildwindow(_:ordered:))
