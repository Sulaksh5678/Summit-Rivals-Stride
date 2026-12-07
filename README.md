# Summit Rivals — Stride migration R1

**Source preview. Not a compiled or play-tested Windows release.** This expands the uploaded single-car/single-track Stride slice using the original V30 Godot 3.6.3 export. The original V30 executable is not used by the new runtime. The .NET 10 / Stride 4.4.3 toolkit preview.70 package versions from the supplied slice are retained. See `Start-Here.txt` for build and launch instructions.

## Native source implementation

- 12 recovered original car meshes with five body/wheel parts per model; nine supplied low-detail variants. Car geometry is not replaced with placeholders. The full-resolution SRMs are kept alongside lower-detail assets. Vertex colors are used by PBR materials instead of averaging an entire surface into a single tint.
- 17 courses from V30 catalog: seven imported mesh/texture/route packs retained, ten generated roads reconstructed by porting V30 course equations. The procedural roadside scenery is newly approximated, not an exact port of the Godot scenery generator. The original high-resolution authoring assets are not present in the export for all maps.
- Asphalt and shoulder texture maps, mipmapped texture loading, per-vertex paint, PBR metallic/gloss materials, gradient sky lighting, directional shadows and selectable MSAA. Road markings separated with a small depth offset; a single circuit seam avoids overlapping repeated road geometry. Alpha-cutoff scenery material support. High-detail original image files and low-detail preview variants retained. No claim of photorealism without visual testing. Glass blending, HDR photo sky, clearcoat, SSR, normal maps and improved dust particles remain future work.
- Four-racer offline gameplay code, AI lookahead and curve speed control, countdown, progress, circuit laps, results readout, reset, pause-style hold and restart. Native Bepu collision bodies, per-wheel suspension and measured wheel radii, friction-circle tire forces, speed-sensitive steering, drift, automatic progressive nitro and camera smoothing. No automatic steering for player. Physical handling and collision response need actual testing.
- Five presets: Low 960x540, Medium 1280x720, High 1920x1080, Ultra 2560x1440, Extreme 3840x2160. Low/Medium use lower-resolution textures and low-detail cars where available. Higher modes use original player meshes, shadows and MSAA; AI uses reduced meshes where available. Course geometry divided into 128m sections, with bounded visual visibility, cached texture loads and model reuse. These are design changes, not measured FPS gains.
- Windows garage launcher (PowerShell / WinForms), uses original V30 garage background, car/course selection, preset, opponents, lap count, VSync, 30/60/90/120/144/unlimited FPS target and local settings persistence. Independent native game executable arguments can be used without the launcher. FPS cap is a best-effort frame pacing target, not guaranteed.
- Recovered audio files retained; seven converted WAV files for engine crossfade, skid, nitro, count and race music. Sound code uses runtime toolkit audio and graceful initialization error reporting. Audio playback untested.

## Controls
A accelerate; Z brake/reverse; left/right steer; Z+arrow drift at speed; blue pads automatic boost; R reset; P pause-style hold; F5 restart; M mute; Esc return to launcher.

## Compatibility and known gaps

The original Windows ZIP had a .pck resource pack, not a full Godot editor source archive. All 304 pack entries were recovered and checked against their embedded MD5 digests. The export contains 20 catalog vehicle definitions, but only 12 standalone car meshes; eight cars are generated in the original Godot source. They are listed in the catalog but intentionally unavailable rather than substituted. The original Godot scripts and asset inventory are provided in `Reference` for subsequent feature porting. Full original authored models/materials are not recoverable from this export. The seven imported scenery packs contain textures already labelled low in the Godot export, so a higher display resolution cannot reconstruct missing detail. Character system, LAN, car purchase/upgrades, full original garage/UI and campaign saves are not ported. No guarantee of zero lag, no flickering, 120 FPS or gameplay equivalence.

## Verification

`Asset-Validation.txt` reports the independent binary and JSON data checks performed in the current session. `Tools/validate_assets.py` can repeat them using Python 3. The native `--validate-assets` mode additionally checks loaders on a machine with .NET/Stride. The environment here has no .NET SDK, no installed Stride runtime and no NuGet network access. Consequently **no new C# compilation, Windows executable build, graphical run, real FPS benchmark, or vehicle gameplay test was possible**. Build errors are possible; `Build-Windows.bat` and `Launch-Windows.bat` record logs. The previous slice's stated compilation status applies only to that old source, not this expanded build. Do not delete your original Godot version.

## API references
- https://stride3d.github.io/stride-community-toolkit/manual/code-only/scene-setup.html
- https://stride3d.github.io/stride-community-toolkit/manual/rendering/materials.html
- https://stride3d.github.io/stride-community-toolkit/manual/rendering/text-overlay.html
- https://stride3d.github.io/stride-community-toolkit/manual/audio-extensions/index.html
- https://doc.stride3d.net/latest/en/manual/physics/index.html

Original asset notices in `Reference/`, including credits and licenses. Assets remain subject to their original licenses.
