# Mshin Camera and Touch UX Redesign

## Phase 1 audit (Godot 4.3 / GL Compatibility)

The existing `CameraController.gd` already implements screen-ray pan, bounded zoom, two-finger focal anchoring, inertia, yaw twist, and a stationary-anchor pitch heuristic. It is not a blank-slate system and should not be replaced wholesale.

### Confirmed architectural issues

- `CameraController` and `CityInput` both receive touch streams in `_unhandled_input` and coordinate through separate pointer dictionaries and takeover methods. This creates distributed gesture ownership and duplicated cancellation state.
- The two-finger path previously inferred rotation/tilt from a stationary-finger heuristic. Since Godot delivers pointer drag events independently, this could misclassify the first half of a coordinated two-finger gesture.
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
- Two-finger mobile gesture: pointer changes are accumulated and flushed once per frame. When both fingers move, radial distance change selects pinch, coordinated vertical motion selects tilt, and pair twist selects yaw. When one finger remains fixed, radial motion still pinches while tangential horizontal/vertical movement controls yaw/tilt around that pivot. The midpoint ground point is re-anchored after camera transforms, and any pending sample is flushed before touch release.
- Desktop InputMap: middle mouse pan, wheel zoom, configurable orbit/tilt actions and reset action.

## Gesture ownership table

| Context | Owner | Behavior |
|---|---|---|
| HUD/control hit | HUD | UI only; camera is blocked |
| Road construction mode | CityInput/RoadSystem | Road stroke; no camera takeover |
| Building tap/hold | CityInput | Select/move contract preserved |
| One-finger city drag after tap slop | CameraController | Pan until all pointers release/cancel |
| Two-finger city gesture | CameraController | Pinch + midpoint pan; paired rotation and coordinated vertical tilt |
| Desktop middle drag | CameraController | Pan |
| Desktop wheel | CameraController | Zoom |
| HUD camera controls / desktop actions | CameraController | Orbit, tilt, reset |

## Verification plan

Automated Godot tests cover deterministic two-finger distance/centroid geometry, wrapped rotation angles, signed rotation, tilt classification, finite-value guards, zoom bounds, pitch/yaw bounds, reset state, cancellation cleanup, and scene rig references. Gameplay smoke tests must continue to cover road drawing, building selection and move flows. Headless tests cannot prove Android touch feel, so a manual Android checklist remains mandatory.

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


## Implementation progress — 2026-12-06

- Replaced the all-pointers-must-move gate with frame-batched pointer sampling, preserving coordinated two-finger gestures while supporting a stationary pivot.
- Corrected pinch direction so increasing finger separation moves the camera closer (zoom in).
- Preserved midpoint anchoring through zoom, pan, rotation, and tilt when the ground ray intersects the ground plane.
- Added finite-value and ray-plane validation before applying focal corrections.
- Added deterministic smoke assertions for two-finger geometry, stationary-pivot pinch, yaw and tilt, and frame-batched sampling.
- Reframed the opening camera on the starter city (`(-9, 0, 2.5)`, zoom distance `70`) after the real WebGL capture showed the prior wide coastal view presented an almost uniform green field.
- Not yet verified: Godot 4.3 parse/smoke execution, real Chromium WebGL multi-touch, Android hardware behavior, and visual screenshots.


## Phase 5 — stationary-pivot gesture stability

- Stationary-pivot input now uses three-way directional classification: clearly radial movement is pinch, clearly tangential movement is yaw/tilt, and diagonal/ambiguous samples are ignored for camera transform selection.
- The classifier uses normalized vector alignment rather than raw pixel distance, so behavior is consistent across viewport resolutions.
- The deadzone is applied before mode selection; sub-deadzone movement cannot trigger a camera transform.
- Pointer identity is not assumed: either finger may be the stationary pivot and the same classification contract applies.
- Regression coverage includes radial, tangential, diagonal/ambiguous, sub-deadzone, and reversed-pointer movement.
- This phase does not change one-finger pan, road drawing ownership, HUD input isolation, zoom limits, or camera bounds.


## Phase 6 — touch interruption recovery

- CameraController and CityInput both clear their independent pointer ownership when Godot reports application focus loss.
- CityInput treats focus loss as cancellation, never as a successful pointer release: in-progress building moves are rolled back and unconfirmed road strokes/previews are discarded.
- The selected building placement tool is preserved; focus recovery does not silently exit placement mode.
- Pointer IDs, tap/hold timers, emulated mouse state, multi-touch ownership and road stroke state are cleared together.
- Regression checks verify the focus-loss trigger, no-op behavior for ordinary notifications, move rollback, road preview cancellation, and placement-mode preservation.
- This does not claim coverage of every platform-specific OS interruption; Chromium and Android runtime acceptance remain required.


## Phase 7 — gameplay-owned touch isolation

- Two-finger camera transforms are permitted only when CityInput does not report an active gameplay-owned mode.
- Building placement, building movement, bulldoze modes and road construction must not be modified by a pinch/orbit/tilt gesture.
- While gameplay owns the world, pending two-finger samples are discarded and the gesture baseline is refreshed. If ownership changes during a gesture, accumulated movement cannot produce a delayed camera jump.
- Regression checks cover allowed two-finger input, blocked gameplay ownership, and rejection of one-pointer transform sessions.
- This phase preserves normal map gestures when no gameplay tool owns the world; physical Android feel still requires device acceptance.
