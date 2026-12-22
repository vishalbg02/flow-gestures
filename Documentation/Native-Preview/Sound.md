# FLOW sound

In Controls, enable Sound to allow volume and quick mute for this session.
Leave it off to keep audio untouched. If live gestures are already running,
stop them first, enable Sound and review the bindings before starting again.
Sound can be disabled immediately, including while gestures are running.
An already submitted hardware change cannot be recalled by disabling Sound.

## Device behavior

- Enabling reads the default output. This initial read changes no settings.
  The card refreshes every two seconds while visible and FLOW is active.
- Drag to preview and release to set a level. Keyboard and accessibility
  adjustments commit a step at a time. Muted outputs reject level changes.
  Only an explicit mute toggle can request unmuting.
- FLOW rechecks the captured device, property, volume and mute state before
  committing. A changed level cancels a stale adjustment. A changed route or
  unreadable state turns Sound off. Core Audio cannot guarantee a device stays
  connected or unchanged between the last read and the write.
- FLOW requires a writable virtual main volume or main output scalar, plus
  readable main mute. Fixed or channel-only outputs are unsupported.
  Read-only mute disables the toggle. FLOW never writes per-channel levels.
- One write is followed by immediate verification and, if needed, up to eight
  further reads about 40 ms apart. Overlapping writes are blocked. A failed
  read, rejected write, or unconfirmed change disarms Sound. Check the actual
  level in macOS after a failed verification. FLOW never retries the write or
  applies a corrective change to another device.

## Verification

Run `swift test --filter OutputSoundTests`. All ten tests inject an in-memory
output. They exercise opt-in, bounds, unsupported outputs, mute preservation,
stale state, device switches, rejected changes, delayed readback, cancellation
and timeouts. A separate read-only check on the development Mac found a
writable output level and readable, writable mute. No physical output write
was attempted during these checks. Hardware response times and behavior on
other devices remain unverified.

## Sources reviewed

The lab in `TrackpadLab/Sources/Audio.swift` provided a local reference for
output property checks. [EdgeControl](https://github.com/leecdiang/EdgeControl/blob/82d99ac2c71acde7c923bed84ba1c924f2ff083e/EdgeControl/Actions/VolumeController.swift#L23-L48)
illustrates keeping a device consistent during a gesture.
[SlideSense](https://github.com/shashvat1965/slidesense/blob/d12461f907f4c3966f585b0dcf04ba751b8aa27b/Sources/SlideSenseCore/System/AudioController.swift#L185-L244)
illustrates volume control fallbacks. FLOW uses a shared output control only.
Apple documents asynchronous property changes in
[AudioObjectSetPropertyData](https://developer.apple.com/documentation/coreaudio/audioobjectsetpropertydata(_:_:_:_:_:_:)).
FLOW performs bounded readback and never treats a successful write call alone
as proof that the requested value was applied.
