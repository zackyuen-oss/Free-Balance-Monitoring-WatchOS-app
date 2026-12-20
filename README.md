# Balance Monitor

An Apple Watch + iPhone prototype that passively records wrist motion, spots unusual walking
patterns (compared with the wearer's own baseline), flags stumbles and possible falls, and
produces a report (PDF, CSV, Excel) that can be shared with a doctor.

> **Status: early prototype, untested on real users.** All detection thresholds are
> starting guesses and must be calibrated with real recorded data before anyone relies on this.

> **Not a medical device.** This is wellness information only. It does not diagnose, predict
> falls, or replace Apple's built-in Fall Detection and Emergency SOS.

## What it does

- **Always-on capture:** `CMSensorRecorder` records 50 Hz accelerometer data in the background
  (no workout session needed).
- **Analysis (watch, background):** finds walking bouts; computes cadence, step-time variability,
  rhythm regularity, symmetry and jerk; detects stumble and possible-fall candidates.
- **Personal baseline:** flags bouts that are unusual for *this person* (robust z-scores over 14 days).
- **Alerts:** time-sensitive notifications for a possible fall with **I'm OK / Call my contact**,
  plus reminders; repeated unsteady walking and stumble clusters.
- **iPhone dashboard:** trends, events, Apple Health walking metrics (steadiness, asymmetry,
  double support, speed, falls).
- **Export:** one-page PDF report, CSV files, Excel workbook (.xlsx).

## Known limits

- Alerts are retrospective: data is read back in batches, so they can arrive up to about an hour late.
- Wrist-only accelerometer; arm swing, carried items and walking aids affect the signal.
- Calling a contact needs one user tap; apps cannot place calls or texts silently.
- No remote caregiver alerts (would need a server).

## Project layout

```
Shared/   models, gait analyzer, baseline model, sync, emergency contact   (both targets)
Watch/    recorder, pipeline, notifications, fall responder, watch UI      (watch target)
Phone/    store, Health reader, dashboard, export (PDF/CSV/XLSX), settings (iPhone target)
```

## Build

1. In Xcode create an **iOS App with Watch App** (SwiftUI). Delete the template `@main` and `ContentView` files.
2. Add the folders above to the matching targets (Shared files in both).
3. Deployment targets: iOS 17+, watchOS 10+.
4. Watch target: `NSMotionUsageDescription`; optional Time Sensitive Notifications capability.
5. iPhone target: HealthKit capability and `NSHealthShareUsageDescription`.
6. Run on a real iPhone and Apple Watch (the simulator has no real motion data).

## Calibrating

Tune `GaitAnalyzer.Config` using your own recordings: normal walks, deliberate stumbles,
shuffling, sitting down hard. Validate against clinical measures (e.g. Timed Up and Go) before
making any claims.

## Privacy

Processing happens on the watch and iPhone. Nothing is sent to a server. Exported files are not
encrypted. Do not commit exported health data.
