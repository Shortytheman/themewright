# Changelog

## Unreleased
- README: link to the Full version on itch.io; licence file is now `LICENSE`.

## 0.1.0 (December 2026)
- Automatic 9-slice margins: lines that change only a little (gradients, noise) stretch; borders, rounded corners and ornaments don't. Adapts to textured art.
- Background removal for elements on one flat colour, including drop shadows and glows on coloured backgrounds; trimming; scaling.
- Works on JPEG, upscaled and noisy art: noise is detected and smoothed out before measuring.
- StyleBoxTexture export and a margin preview at several sizes.
- Full: sheet splitting in reading order, role guessing (panel, button and states, field, progress bar), generated hover/pressed/disabled states and focus outline, tiled textured middles, Theme export with readable text colours, live preview with real controls, command line.
- Lite and Full builds (`node build/build.mjs`), each tested in a fresh project (`node tests/editions.mjs`).
