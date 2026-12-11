# Mshin Camera and Touch UX Redesign

## Phase 1 audit (Godot 4.3 / GL Compatibility)

The existing `CameraController.gd` already implements screen-ray pan, bounded zoom, two-finger focal anchoring, inertia, yaw twist, and a stationary-anchor pitch heuristic. It is not a blank-slate system and should not be replaced wholesale.

### Confirmed architectural issues

- `CameraController` and `CityInput` both receive touch streams in `_unhandled_input` and coordinate through separate pointer dictionaries and takeover methods. This creates distributed gesture ownership and duplicated cancellation state.
- The two-finger path combines pinch, centroid pan, twist orbit, and a stationary-finger pitch heuristic. A normal pinch can therefore compete with orbit, while tilt depends on a deliberately stationary finger.
- The camera scene currently contains only `CameraRig -> Camera3D`; pan, yaw and pitch are implemented partly by mutating the rig and partly by directly positioning/aiming the camera.
- Desktop support is based on raw mouse button constants (left drag and wheel). A complete, rebindable InputMap contract for pan/orbit/tilt/reset is not present in the inspected project configuration.
- Existing city input deliberately preserves tap/hold building selection and gives road strokes priority. These gameplay contracts must remain intact.
- Camera panning is currently disabled in road mode. This is a deliberate restriction in the current code and must be revisited against road-placement UX, not silently changed.

## Phase 2 target architecture

- `CameraRig`: world-space horizontal pan target; owns city bounds and inertial translation.
- `OrbitPivot`: yaw only.
- `TiltPivot`: pitch only.
- `Camera3D`: zoom distance and perspective/orthographic projection only.
- `CameraController`: single owner of camera motion, smoothing, bounds, reset/focus and desktop actions.
- `CityInput`: retains taps, long-press, building placement/move and road strokes. A drag only transfers to camera after the existing tap slop; road-mode strokes remain exclusively owned by RoadSystem/CityInput.
- HUD camera controls: compact translucent orbit/tilt/reset controls; no required stationary-finger gesture.
- Two-finger mobile gesture: pinch zoom with midpoint focal anchoring; when one finger remains stationary, vertical movement of the other adjusts camera pitch and tangential movement adjusts yaw. Radial movement remains a pinch.
- Desktop InputMap: middle mouse pan, wheel zoom, configurable orbit/tilt actions and reset action.

## Gesture ownership table

| Context | Owner | Behavior |
|---|---|---|
| HUD/control hit | HUD | UI only; camera is blocked |
| Road construction mode | CityInput/RoadSystem | Road stroke; no camera takeover |
| Building tap/hold | CityInput | Select/move contract preserved |
| One-finger city drag after tap slop | CameraController | Pan until all pointers release/cancel |
| Two-finger city gesture | CameraController | Pinch + focal midpoint; stationary-anchor vertical drag tilts; tangential drag orbits |
| Desktop middle drag | CameraController | Pan |
| Desktop wheel | CameraController | Zoom |
| HUD camera controls / desktop actions | CameraController | Orbit, tilt, reset |

## Verification plan

Automated Godot tests will cover deterministic math, zoom bounds, pan bounds, pitch/yaw bounds, reset state, cancellation cleanup, and scene rig references. Gameplay smoke tests must continue to cover road drawing, building selection and move flows. Headless tests cannot prove Android touch feel, so a manual Android checklist remains mandatory.

## Android manual acceptance checklist

1. Pan in all four directions using one finger; release and verify inertia settles without drift.
2. Tap a building without moving; verify selection remains a tap, not a pan.
3. Drag from a building beyond tap slop; verify pan takeover and no accidental selection.
4. Pinch in/out repeatedly at city center and over a target building; verify focal anchoring and zoom bounds.
5. Use orbit/tilt controls while idle and during inertia; verify controls do not trigger world actions.
6. Enter road mode; draw, cancel and commit roads; verify camera gestures do not steal the stroke.
7. Tap and scroll every HUD panel; verify no camera movement behind the UI.
8. Interrupt touch by app focus loss, orientation change, or OS gesture; verify all pointer state resets.
9. Repeat on a low-end Android device with low-quality rendering enabled and check for visible frame-time spikes.

Real-device testing must be reported separately from CI/headless results.
