# Changelog

## 0.2.0 (December 2026)
- Role guessing uses colour too: of several long thin bars, the two most alike are the progress bar (the brighter, more colourful one is the fill); a wide dark box is a text field even when it is long; a grey copy of the button is its disabled state, a lighter or darker one hover or pressed, and a button in another colour is left as its own element instead of becoming "hover".
- Pill-shaped bars and buttons (round ends as tall as the element) get proper top and bottom margins, measured between the end caps: no more streaks in a stretched 2 px sliver.
- Grainy art (JPEG noise) counts as textured and is repeated, not stretched. Textured middles repeat only along the length of bars and wide buttons, and their slow light change is evened out first, so repeats don't show steps.
- Generated hover, pressed and disabled buttons use the normal button's margins.
- Background removal splits the outermost pixels back into art colour and transparency (no lilac or reddish rim on magenta sheets).
- Margins within 4 px of each other on opposite sides are made equal.
- Theme: a light panel's dark text goes on a PanelLabel variation and on tooltips, not on every Label.
- README: link to the Full version on itch.io; licence file is now `LICENSE`.

## 0.1.0 (December 2026)
- Automatic 9-slice margins: lines that change only a little (gradients, noise) stretch; borders, rounded corners and ornaments don't. Adapts to textured art.
- Background removal for elements on one flat colour, including drop shadows and glows on coloured backgrounds; trimming; scaling.
- Works on JPEG, upscaled and noisy art: noise is detected and smoothed out before measuring.
- StyleBoxTexture export and a margin preview at several sizes.
- Full: sheet splitting in reading order, role guessing (panel, button and states, field, progress bar), generated hover/pressed/disabled states and focus outline, tiled textured middles, Theme export with readable text colours, live preview with real controls, command line.
- Lite and Full builds (`node build/build.mjs`), each tested in a fresh project (`node tests/editions.mjs`).
