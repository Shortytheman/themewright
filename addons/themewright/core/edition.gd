@tool
extends RefCounted
## Which edition this is. The build script sets FULL to false for Themewright Lite, which leaves
## out sheet.gd, states.gd, theme_writer.gd and cli.gd.

const FULL: bool = false
