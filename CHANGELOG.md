# CHANGELOG

## Unreleased

- `<clipPath>` support: `clip-path="url(#id)"` on groups and shapes, `clip-rule`, the clip's own `transform`, definitions anywhere in the document (inside `<defs>`, a `<mask>`, or at top level). `clipPathUnits="objectBoundingBox"` is treated as user space.
- Luminance `<mask>` support: `mask="url(#id)"`, with the `maskUnits="userSpaceOnUse"` region. Without a user-space region the mask is unbounded.
- `visibility` (inherited, a child can set `visible` again) and `display="none"` (removes the subtree), both static and animated.
- `fill-rule="evenodd"`.
- Fixed: presentation attributes on the root `<svg>` (e.g. `fill="none"`) were ignored, so stroke-only paths were filled black.
- Fixed: a `calcMode="discrete"` animation landing exactly on a key time held the previous value instead of switching.
- Fixed: giving only `width` or only `height` took the other side from the SVG's intrinsic size, so `height: 100` on a 500×250 SVG laid out 500×100 with the art letterboxed inside; the missing side now follows the aspect ratio.
- Fixed: `AnimatedSvg.asset` / `SvgFrame.asset` without an explicit `bundle` looked up `DefaultAssetBundle` from `initState`, which asserts whenever a `DefaultAssetBundle` is in the tree (any `MaterialApp`). The first load now starts in `didChangeDependencies`.
- Fixed: `<animate attributeName="d">` (and any other list of numbers such as `points`) stepped between keyframes instead of morphing; it now interpolates number by number when both keyframes share their commands, and steps otherwise.


## [2.2.0]

- chore: standardize README and CI/CD workflows, remove donation links, update contact info and repository links
- chore: resolve analyzer issues

## [0.2.0]

- `colorMap` on `SvgFrame` and `AnimatedSvg`: a `Map<Color, Color>` that replaces the SVG's own `fill` / `stroke` paints as it renders, so one asset can serve any number of palettes. Matching is on the parsed colour rather than the text in the file (`white`, `#fff` and `#ffffff` are one key) and ignores alpha; the source's alpha multiplies into the replacement's.
- The swap is applied to the parsed tree — keyframes included — and cached per palette. An SVG that animates its own `fill` therefore interpolates in the replacement palette instead of only matching where it lands on a keyframe, and the painter's per-frame cost is unchanged.
- `SvgNode` and `SvgShape` are now `sealed`. Breaking only for code outside this package that subclassed them (nothing did); in exchange, adding a shape can no longer silently skip a tree walk.
- Fixed: an interpolated `<animate>` colour lost its alpha channel on the way back into the live attribute map, so a fade between two `rgba()` keyframes rendered opaque.
- Parse cache raised from 32 to 64 entries, since a recoloured tree is held alongside the one it was derived from.

## [0.1.0]

- Initial release
