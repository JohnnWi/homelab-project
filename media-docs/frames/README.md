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

Fitting rule: the real captures (720×1280) are letterboxed **by width** into
the taller screen areas; the bars are filled by extending the captures' own
edge rows. No part of a capture is cropped, stretched or otherwise modified.

The video presentation work should use these same framed PNGs
(`media-docs/screenshot-1.7.0/framed-*-zoe-*.png`).
