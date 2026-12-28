# Mshin city-name form: Android IME and WebGL behavior

## Runtime contract

The Settings > Change City Name form uses Godot 4.3's native LineEdit and DisplayServer.virtual_keyboard_show() path. Android supplies its real Input Method Editor (IME); WebGL delegates to the mobile browser's virtual keyboard. No in-game keyboard is created.

The game does not control the Android IME window's width, docking edge, floating mode, or split-keyboard mode. Android owns that window. A guaranteed side-by-side arrangement with the form on the left and the keyboard on the right is therefore not a portable application capability. The implementation uses the best app-owned fallback: while a landscape IME is visible, the form is constrained to the left portion of the remaining Godot viewport, with vertical scrolling retained for the field and Save/Cancel actions. If the device shows a full-width bottom keyboard, the app cannot force it to move to the right.

## Resize and dismissal

The layout policy accounts for both common behaviors:
- Resize: Android/browser reduces the app viewport; the form uses the reduced height without subtracting keyboard height twice.
- Overlay/pan: the app viewport remains full-sized; the reported virtual keyboard height is excluded from the available form area.

The active modal polls IME visibility so pressing Android Back or dismissing the browser keyboard restores the normal centered form even when the platform does not emit a viewport resize event. The modal is a CanvasLayer overlay; it does not change camera transforms, game orientation settings, or audio playback state. The existing game pause and touch-routing behavior remains in place.

## WebGL

The Web export keeps Godot's html/experimental_virtual_keyboard option enabled and uses the same LineEdit/virtual-keyboard API. The browser decides keyboard geometry and viewport behavior. Android-specific window or manifest settings are not applied to WebGL.

## Validation boundary

CityKeyboardLayoutSmoke.gd validates the layout policy for overlay, resize, dismissal, and portrait cases. The standard CI workflow also parses the Godot project and exports an Android debug APK. Those checks do not prove behavior on a physical Android device or every browser/device IME. Physical-device validation must record the device model, Android version, screen resolution, and whether the IME resized or overlaid the game. Do not mark native IME UX as physically verified from a successful APK export alone.