# Pokam — Flutter UI asset pack

Recreated standalone artwork based on the redesigned Pokam mockups. SVG files contain true vector geometry; their PNG counterparts have transparent backgrounds. The café photograph is a separate newly generated raster asset, not a crop from a mockup.

## Asset inventory

| Asset | Use | Suggested display size |
| --- | --- | --- |
| empty_nearby.svg / .png | Discover: “It’s quiet here” | width 220–260 dp |
| empty_my_plans.svg / .png | My plans: no upcoming plans | width 210–260 dp |
| empty_activity.svg / .png | Activity: “You’re caught up” | width 180–220 dp |
| avatar_placeholder.svg / .png | Profile and onboarding placeholder | 72–88 dp |
| meetup_hero.png | Discover banner and welcome screen | full content width |
| location_pin.svg / .png | Selected area map marker | 32×40 dp |
| pokam_brand_mark.svg / .png | Optional alternate app mark | 36–44 dp |

Use the existing production logo if available; the alternate mark is a close recreation, not a replacement for a canonical logo file.

## Instructions for the Flutter coding agent

1. Copy the desired files into the project directory `assets/pokam/`. Preserve existing assets and project conventions.
2. Register that directory in the existing `flutter.assets` section of pubspec.yaml:
   ```yaml
   flutter:
     assets:
       - assets/pokam/
   ```
3. Use the existing SVG renderer if present. If not installed, use PNG versions or add a compatible flutter_svg dependency after checking the existing SDK and dependency constraints.
4. Use `SvgPicture.asset('assets/pokam/empty_nearby.svg', width: 240, fit: BoxFit.contain, excludeFromSemantics: true)` for decorative empty-state art. Change file names and sizes per screen. Use the PNG alternatives with `Image.asset`.
5. Render all headings, descriptions, and buttons as real Flutter widgets, not embedded in artwork. Preserve translations, dynamic data, navigation, business logic, accessibility, and privacy behavior.
6. Use the café photo in a clipped 24dp-radius hero with `BoxFit.cover`, then apply a separate left-to-right dark forest/transparent gradient behind the title for readability. Welcome screen can reuse the image without the gradient.
7. Use existing map services for a real map preview. Do not substitute a fabricated static map or reveal exact private location. Use the location marker only with the actual area-selection flow.
8. Keep one shared bottom navigation component across screens. Keep existing icons, use 48dp minimum touch targets and avoid fake notification counts or plan data.
9. Use brand tokens: forest #123C2E; lime #D9FA70; ivory #FAF8EF; sage #E4EFE3; charcoal #15221C. Verify contrast, compact layouts and text scaling on actual Android devices.
10. Render and test Discover, My plans, Activity, Profile and onboarding on small and large screens. Show empty artwork only when corresponding data is genuinely empty; do not replace loading or error states.

These illustrations are visual recreations, not pixel-perfect extractions of the generated mockups. The photo is a newly generated compatible image. All artwork is intentionally text-free so it works with Malayalam and English.
