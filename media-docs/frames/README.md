# Device frames used for the screenshots

The framed screenshots in `media-docs/screenshot-1.7.0/` (`framed-iphone-zoe-*.png`,
`framed-android-zoe-*.png`) use the author's own device mockups, recovered on
2026-12-30 at the author's request:

- **iPhone frame** — from the author's private **ZoeWallet** project
  (`landing-alternative/` mockup): the overlay outline
  `iphone-15-pro-max.webp` in this folder (644×1336, transparent screen cutout),
  applied over a black bezel exactly as in that landing (`.phone` 322×668 CSS px,
  screen inset 5 CSS px, radius 45 CSS px, Dynamic Island and home indicator
  drawn as in the CSS). Only the empty frame was copied — no ZoeWallet content
  or branding.
- **Android frame** — from the author's personal site **ciprianiandrea.com**
  (`src/components/Lab.astro`, `.phone--android`: a Pixel 9 Pro in obsidian).
  It is a CSS frame, re-rendered as an image with the same geometry
  (aspect 72/152.8; rim padding 1.3 cqw, rim radius 14 cqw, bezel padding
  2.8 cqw, screen radius 10 cqw, punch-hole camera Ø 4.4 cqw at top 5.2 cqw,
  side keys on the right). ZoeWallet had no Android frame, so this is the
  fallback the author indicated.

Fitting rule (updated 2026-12-30): the Android captures are the tall Redroid captures
(768×1648, app v1.7.0) in this folder. Android frame: COVER anchored at the
top, symmetric side crop ≤2% — the Android status bar and gesture pill belong
to that frame and stay. iPhone frame: the capture is first cropped **below
the Android status bar and above the Android system navigation area**, so
only the app area is used; it is scaled by width and the safe-area zones
behind the Dynamic Island and the home indicator are filled by extending the
app's own edge rows. No Android status or navigation element ever appears
inside the iPhone frame, and no app content is cut.

Since 2026-12-30 the iPhone frame holds real iOS captures instead
(1206×2622, produced by the iOS UI tests in CI; raw files `*-ios.png`
in `media-docs/screenshot-1.7.0/`). iPhone fitting for them: crop
below the iOS status bar and above the home-indicator area, scale by
width into the same screen area, and fill the safe-area zones by
extending the app's own edge rows, exactly as above; the Dynamic
Island and the home indicator are drawn as in the landing CSS. The
one exception is `connect-beszel`, which still shows the Android
capture: the CI screenshot flow does not produce that screen.

The video presentation work should use these same framed PNGs
(`media-docs/screenshot-1.7.0/framed-*-zoe-*.png`).
