# Themewright Lite: 9-slice UI art for Godot 4, automatically

> Free, MIT licensed. Not affiliated with the Godot Foundation.

![A panel and a button stretched to several sizes with their 9-slice margins](media/before-after.png)

Drop a panel or button image into the dock and get a `StyleBoxTexture` with the right 9-slice
margins: corners and ornaments stay crisp, the plain middle stretches.

- **Automatic margins:** finds where the frame ends and the stretchable middle starts.
- **Background removal:** images on one flat background colour are cut out for you.
- **Preview** of every element at several sizes, with the margin lines drawn in.

Tested on Godot 4.7. Editor only: nothing is added to your exported game.

## Install
1. Copy `addons/themewright` into your project.
2. Enable **Themewright Lite** in Project → Project Settings → Plugins.
3. The **Themewright** dock appears at the top left.

## Use
1. Drag one or more UI images into **UI image(s)** and pick an output folder.
2. Optional: **Scale** (generated art is often too big; 0.5 halves it).
3. Press **Make styles**. Each image gets `<name>_<role>.png` and `.tres`; use the `.tres` as a
   `StyleBox` (for example *Theme Overrides → Styles* on a Button or Panel).

## Themewright Full
- **Whole UI sheets** cut up, each element recognised (panel, button, field, bar).
- **Hover, pressed and disabled buttons** generated, plus a focus outline.
- **A ready Theme** for every Button, Panel, LineEdit and ProgressBar, with readable text colours.
- Tiled textured middles, a live preview with real controls, and a command line.

**Get Themewright Full on itch.io:** https://shortytheman.itch.io/themewright. All three tools are also sold together as a bundle, linked from that page.

## More free tools for Godot 4
- [Spritelift](https://github.com/Shortytheman/spritelift): clean up AI-generated sprite sheets (soft background removal, grid cutting)
- [Tilewright](https://github.com/Shortytheman/tilewright): make any texture tile seamlessly

## License
MIT, see the `LICENSE` file.
