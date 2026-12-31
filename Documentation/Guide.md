# FLOW user guide

[Back to FLOW](../README.md)

## Start and stop

The first time you open FLOW, its window shows you around. After that FLOW opens straight into the menu bar with your gestures on and no window. Click its icon at the top of the screen for the controls, or choose **Open FLOW** there for the full window.

To begin, choose **Turn on gestures** in Controls. Include volume and mute if you want sound control. Close the menu and use your trackpad in Controls or in any other app. You can pause from the menu bar.

To keep gestures active, choose **Keep running in menu bar** in Controls, click the red close button or press **⌘W**. Click the FLOW icon at the top of your screen and choose **Open FLOW** to reopen the window. **Quit FLOW** (**⌘Q** or the power button in the menu bar) asks first, then exits the app. Opening FLOW again starts your gestures. If FLOW closes unexpectedly twice in a row, gestures stay off until you turn them on. To keep FLOW in the Dock as well, turn off **Settings → General → Startup → Menu bar only**.

To start FLOW automatically, leave **Open FLOW when I sign in** on the first time you turn on gestures in Controls, or use **Settings → General → Startup → Open at login**. FLOW then opens in the menu bar without a window. Turn off **Start gestures when FLOW opens** in the same place if you prefer to start gestures yourself.

FLOW asks before it quits. Turn that off under **Settings → General → Startup → Ask before quitting**. A restart or shutdown is never held up.

## Gestures

With the default profile, touch the middle of the **right edge** lightly with one finger. Move left about 1–2 cm, then turn up or down about 2 cm. Volume changes as you slide. Reverse direction to fine-tune the level and lift to finish. Use the **left edge** and move right first for brightness. A straight slide is ignored.

**Hold Option** before touching the top or bottom edge. Take your time. Move about 1–2 cm toward the center, then slide left or right about 2 cm and lift. Keep Option down to repeat. For mute or playback, hold Option through two quick taps in a corner or at the bottom center.

**Easy mode**, at the top of Gestures and in Learn FLOW, replaces every turn with a plain slide that starts at the very edge, with no key to hold. It is easier to learn, but it can react when you point near an edge. Turn it off to get your earlier movements back. **Calibrate** measures a few comfortable slides and suggests a sensitivity.

In **Gestures**, an edge can set volume, screen brightness, keyboard brightness, the microphone level or screen warmth (Night Shift). It can also skip 15 seconds, switch apps, tabs or desktops, undo and redo, arrange the front window, zoom, press keys you record or run an Apple Shortcut. Double taps have nine places: the four corners, the middle of each edge and the center. The top, left, right and center ones always need a held key, so ordinary taps never set them off. A double tap can copy, paste, undo, open or close a tab, open Spotlight or your apps, minimize a window or make it full screen, keep the Mac awake, turn the display off, mute the sound or microphone, open Mission Control, show app windows or the desktop, take a screenshot or lock the screen. Zoom, keys, desktops, windows and the lock screen need permission in System Settings. FLOW asks before a gesture runs a Shortcut for the first time and remembers the answer only on this Mac. Remove approvals in **Settings → Quick Tools**. Some players ignore 15-second skips.

Slides follow your finger. With Easy slides, levels start after about 3 mm and move in 1% steps. In a computer model of ordinary pointing, 5.9% of strokes start an Easy slide by accident. The modeled turns had none.

An Easy slide can start anywhere along an edge, right into the corners. From a corner it follows your direction: up or down for the side, left or right for the top or bottom. A corner double tap still works in the same place. To keep corners out of slides, choose **Not in corners** under **Feel** in the menu bar. A thumb resting on the trackpad no longer cancels a slide, as long as it landed first and stays still.

FLOW keeps the pointer still during level slides. Turn this off under **Feel** in the menu bar.

## Haptics

Choose Off, Light, Medium or Strong under **Haptics** in the menu bar. The trackpad taps as a slide starts, at every 2% and when any other gesture is ready or done. Strong adds a second tap at the end of a level and when a gesture succeeds.

## Levels

In **Settings → Feedback → Volume and brightness**, choose **Live** (default) or **On lift**. Live keeps the last applied level if the slide is interrupted. On lift lets you preview a change and applies it only when you finish. The timing also applies to slider drags and the floating volume strip. Practice never changes device levels.

If Shift + Option is on in **Settings → Feedback → Accuracy**, holding both keys moves the level at half speed.

Brightness follows the display under the pointer. Other monitors than Apple’s need **Settings → General → External monitor brightness**, which is experimental and off by default.

## Profiles and Quick Tools

A profile gives one app its own gestures and tools, or turns FLOW off there. There are presets for study, browsing, development, presenting, video editing and media. Each one opens as a draft to review.

Choose **Quick Tools → Open live picker**, or use its gesture or keyboard shortcut. Press a number to highlight an item, then Return to open it. Escape cancels. Press **⌘K** in FLOW to search for any setting or gesture.

## Permission

Most of FLOW needs no permission. Only gestures that press keys, zoom, undo, switch tabs or desktops, move windows, open Spotlight or lock the screen do, and FLOW never asks by itself. macOS 27.3 moved this permission. Click **Allow…** in Controls, then in **System Settings → Privacy & Security → System & App Protection Override** click **+**, choose FLOW under **Recently Requested**, choose **Override System Protections** and confirm. Choosing single apps is not enough. Earlier versions list FLOW under **Accessibility** or **Device Control and Data Access**.

If a gesture that needs it stops working after you replace FLOW with a differently signed copy, allow it again.

## If something is wrong

If you see **Trackpad reconnected**, touch the pad and lift once. Then start a new gesture. FLOW discards interrupted movements and reconnects on its own if the trackpad stops, the helper falls behind or the Mac slept. A second problem within a minute stops gestures. Use **Controls → Turn on gestures** to start again. Gestures pause while your Mac is locked or asleep and return afterwards. Stopping or pausing them yourself keeps them off.

- **Levels jump back and forth.** Another trackpad edge app is running. Quit one of them.
- **Nothing happens in FLOW’s own window.** Gestures work in Controls. Other FLOW pages, open menus and sheets hold them.
- **You feel no taps.** Check **Haptics** in the menu bar. External trackpads use the weaker system tap.

## Update or remove

Quit FLOW, then replace the app in Applications with the new download. Your settings stay in `~/Library/Application Support/local.flow.studio/`. To remove FLOW, turn off **Open at login**, quit, and delete the app and that folder.
