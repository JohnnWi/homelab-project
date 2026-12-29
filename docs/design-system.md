# Homelab design system

One visual character for both apps, built with each platform's own components. This file is the reference for colours, type, spacing and patterns. If a value here and a value in the code differ, one of them is a bug.

Status: implemented on both platforms - Android (`HomelabAndroid/app/src/main/java/com/homelab/app/ui/theme` and `ui/components`) and iOS (`HomelabSwift/Homelab/DesignSystem` with `HomelabSwift/Homelab/Theme/AppTheme.swift`). Number, date, percentage and sorting rules are settled and shared by both apps.

## Principles

1. **Data first.** The figure is the largest thing in its panel and always uses the text colour. Colour goes to the icon, the meter or the badge next to it.
2. **Healthy is quiet, problems speak.** An expected state is a dot. Anything else gets a glyph and a word.
3. **Colour never works alone.** Every status also has a glyph or a label, and TalkBack or VoiceOver reads it.
4. **One surface language.** Panels are separated by a hairline, not by shadows, glow or blur. Service screens differ only by accent.
5. **Motion explains or stays out.** Up to 200 ms for navigation and 400 ms for a chart that appears. No decorative loops; the only repeating animation is the loading pulse.

## Colour

### Surfaces and text

| Token | Light | Dark | Material 3 role | Use |
|---|---|---|---|---|
| `background` | `#F2F5F6` | `#0B1215` | `background`, `surface` | Page |
| `panel` | `#FFFFFF` | `#131C20` | `surfaceContainerLow` | Panels, cards |
| `panelRaised` | `#F7F9FA` | `#182327` | `surfaceContainer` | Tiles and rows inside a panel |
| `surfaceHigh` | `#E9EEF0` | `#1F2C31` | `surfaceContainerHigh`, `surfaceVariant` | Placeholders, neutral icon tiles; meter track (light) |
| `surfaceHighest` | `#DDE4E7` | `#28373D` | `surfaceContainerHighest` | Neutral badges; meter track (dark) |
| `border` | `#DCE4E7` | `#26343A` | `outlineVariant` | 1 dp panel hairline, dividers |
| `outline` | `#6E7F87` | `#74878F` | `outline` | Text field borders, chart scrub line |
| `text` | `#101A1E` | `#E4ECEE` | `onSurface` | Values, titles |
| `textMuted` | `#4A5B63` | `#A2B3BA` | `onSurfaceVariant` | Labels, details |
| `brand` | `#007562` | `#2FD6B0` | `primary` | Main action, selection |

### Material 3 containers (Android)

| Role | Light (container / on) | Dark (container / on) |
|---|---|---|
| Primary | `#B9F0E1` / `#00382E` | `#0B4A3E` / `#B9F0E1` |
| Secondary | `#D3E4EE` / `#0F2B3B` | `#24404F` / `#D3E4EE` |
| Tertiary | `#E2E5FC` / `#1C2560` | `#323C78` / `#E2E5FC` |
| Error | `#FBE1E0` / `#5C1014` | `#5E1A1C` / `#FFDAD7` |

`secondary` is `#40627A` / `#A8C8DB`, `tertiary` is `#4F5BA6` / `#BAC4FF`. `onPrimary` in dark is `#00382E`: text on a brand button is dark there, never white.

Android's wallpaper palette (dynamic colour) is off. Status and service colours are tuned against these surfaces, and a wallpaper hue can land next to, or on top of, a status colour.

### Status

| Token | Light | Dark | Glyph | Meaning |
|---|---|---|---|---|
| `ok` | `#15702F` | `#4CC764` | check | Running, reachable, healthy |
| `warning` | `#8A5B00` | `#E5B045` | ! | Degraded, updating, close to a limit |
| `error` | `#BA2026` | `#FF8A82` | × | Down, failed, over a limit |
| `info` | `#0A62C4` | `#6CB2FF` | i | Neutral notice, paused by the user |
| `unknown` | `#56676F` | `#9FB0B7` | – | Stopped on purpose, not reported, being checked |

- The tint behind a badge is the same colour at 12% in light and 16% in dark.
- A stopped container or VM is `unknown`, not `error`: someone may have stopped it on purpose. A disabled disk is `error`.
- `violet` (`#6B4BC9` / `#B79CFF`) is for categories such as a data series or a resource type. It never carries a status.
- Status colours follow the theme chosen in the app, not the system theme.

Every text and status colour above has at least 4.5:1 contrast on `background` and `panel`; badge text also has it on its own tint. `outline` has at least 3:1. Recheck when a value changes.

### Service accents

Each service has a brand colour (`ServiceType.brandColor`). The accent used on screen (`ServiceType.primaryColor`) is that colour moved towards black or white only as far as it takes to reach 4.5:1 on `panel`.

- Accent on: panel header icon, meters, main chart series, short labels.
- Never accent on: values, body text, whole cards.
- Page: `background` with an accent wash at the top, 5% in light and 8% in dark, gone at 35% of the height. The top bar is transparent over it.
- Panels, tiles and icon tiles stay neutral on every service screen. The wash at the top of the page is the only accented surface.
- Categories (data series, media types, resource kinds) use the service accent, `info`, `violet` and `outline`, in that order. Green, amber and red are left to status, except where the series is itself a state, such as allowed and blocked queries.
- Colours that carry their own meaning are kept as they are: programming languages in Gitea, labels coloured by the server, brand logos.

## Typography

System font on both platforms (Roboto, SF Pro), so nothing is bundled and accessibility sizes keep working. Figures are tabular, so a value that updates does not move its neighbours.

| Style | Size / line | Weight | Use | iOS style |
|---|---|---|---|---|
| `displaySmall` | 34 / 40 | SemiBold | Home total | `.largeTitle` |
| `headlineLarge` | 30 / 36 | SemiBold | Top-level screen title | `.largeTitle` |
| `headlineMedium` | 26 / 32 | SemiBold | Connection form title | `.title` |
| `headlineSmall` | 22 / 28 | SemiBold | Metric value | `.title2` |
| `titleLarge` | 20 / 26 | SemiBold | Host name, state title | `.title3` |
| `titleMedium` | 16 / 22 | SemiBold | Panel title | `.headline` |
| `titleSmall` | 14 / 20 | SemiBold | Row title, section header | `.subheadline.weight(.semibold)` |
| `bodyLarge` | 16 / 24 | Regular | Long text | `.body` |
| `bodyMedium` | 14 / 20 | Regular | Text, labels in key/value rows | `.subheadline` |
| `bodySmall` | 12 / 16 | Regular | Row detail | `.caption` |
| `labelLarge` | 14 / 20 | Medium | Buttons, trailing values | `.subheadline.weight(.medium)` |
| `labelMedium` | 12 / 16 | Medium | Metric label | `.caption.weight(.medium)` |
| `labelSmall` | 11 / 16 | Medium | Badges, chart labels | `.caption2.weight(.medium)` |

`displayLarge` (48/56) and `displayMedium` (40/48) exist and are not used yet. Nothing is smaller than 11 sp. Titles use sentence case, not capitals. A long figure shrinks to 14 sp before it is cut.

## Spacing

4 dp grid: `xs` 4, `s` 8, `m` 12, `l` 16, `xl` 20, `xxl` 24, `xxxl` 32.

- Screen margin `l`, gap between panels `m`, padding inside a panel `l`, padding inside a tile `m`, gap between tiles `s`.
- Touch targets are at least 48 dp on Android and 44 pt on iOS, whatever the drawn size.

## Shape

| Token | Radius | Use |
|---|---|---|
| `mark` | 4 | Chart and status marks |
| `chip` | 8 | Badges, thumbnails |
| `tile` | 12 | Icon tiles, metric tiles, rows in a panel |
| `field` | 16 | Text fields, buttons, secondary cards |
| `panel` | 20 | Panels |
| `sheet` | 28 | Dialogs, bottom sheets |

A nested shape always uses a smaller step than its container. iOS uses the same radii with `.continuous` corners.

## Service icons

- Source: [selfh.st icons](https://selfh.st/icons/) (`selfhst/icons`, PNG), with the services already bundled as local files kept local.
- The logo is never tinted or cropped. It sits in a tile with the brand colour at 10% in light and 16% in dark; the glyph takes 60–65% of the tile.
- Tile sizes: 40 in cards and lists, 60 in a service header, 80 in the connection form.
- A logo with black parts disappears on a dark tile. Use the `-light` variant there: today Proxmox, Tailscale and GitHub (`selfhstIcon(slug, dark)`).
- While loading or on failure, show the service's fallback symbol in its accent colour, at the same size.

## Components

### Panel

`HomelabPanel`: surface `panel`, 1 dp `border`, radius `panel`, padding `l`, no shadow.

1. Header (optional): 20 dp icon in the accent colour, title in `titleMedium`, then one trailing item: a badge or a count.
2. Content: figures, rows, meter or chart, `s` apart.

One topic per panel. No panel inside a panel: inside, use tiles or rows.

### Metric tile

`MetricTile`, `MetricGrid`: value first in `headlineSmall`, label under it in `labelMedium` muted, optional icon above. Up to three per row, all the same width; an incomplete row keeps the column width.

### List row

`PanelRow` in `PanelRows`: optional leading icon, title in `titleSmall` (one line), detail in `bodySmall` muted (two lines), one trailing value or status. At least 48 dp tall, hairline between rows.

- Fixed-size lists live in one panel. Lists that can reach hundreds of items use one lazy item per entry.
- The same order everywhere: what it is, details, state.

### Key and value

`KeyValueRow`: muted label on the left, value on the right in `labelLarge`. The value wraps; it is not cut.

### Cards, tiles and actions

- `PanelCard`: the panel surface without a header, for items in a long list. Takes `onClick` when the whole item opens.
- `TileCard`: the raised surface inside a panel, radius `tile`. For groups that need a boundary within a panel.
- `ActionTile`: icon over a short label, for commands such as start, stop and restart. A destructive command tints the icon with `error`; the surface stays neutral.
- `IconTile`: neutral square with an accent icon, to lead a row or a header.
- `MetricTile` with `selected` and `onClick` works as a filter for the list under it; the selected one has a `brand` border.
- `SectionHeader`: title, optional count and one trailing action, for a group that sits on the page and not in a panel.
- `CodeBlock`: monospaced, selectable text for logs, configuration and command output.

### Page

`ServicePage` is the frame of every service screen: accent wash, transparent top bar, optional bottom bar, snackbar and floating button. New service screens start from it.

### Forms

- Outlined fields with radius `field`, one per row; two only when they form a pair, such as user and password.
- Switches sit at the end of a row with their label. Exclusive options use a segmented button or filter chips.
- One filled button for the main action. Deleting asks for confirmation in a dialog.
- Validation and connection errors appear in a `Notice` above the fields.

### Status

- `StatusMark`: a dot for `ok`, a badge otherwise. The default at the end of a row. The dot has no visible label: when the word matters, write it next to a `StatusDot`.
- `StatusBadge`: glyph and label on the tone's tint. Use it when the state is the subject of the panel.
- `Notice`: a full-width message on the tone's tint, with an optional action, for something that concerns the whole screen.
- `Tag`: a neutral label for a property that is not a status, such as a protocol or a category.
- `StatusRail` (Home): one mark per instance, in list order. Marks that are not healthy are taller, so they stand out without colour.
- Raw server states (`DISK_DSBL`, `DEGRADED`) are shown as the server sends them.

### Home

1. Title and reorder button.
2. Overview: online out of total, status rail, a badge for each kind of problem.
3. Tailscale, when present.
4. Configured instances in an adaptive grid (cards at least 150 dp wide): icon, dot or refresh button, name, main figure, caption. An offline instance has an `error` border and a badge.
5. Services not configured yet, in smaller cards after the configured ones.

### Service screen

Transparent top bar with title and refresh, instance picker when there is more than one, summary panel, metrics, then detail panels from the most to the least urgent. A section that failed keeps its panel and says so; it does not take the page down.

## Charts and gauges

| Data | Form | Component |
|---|---|---|
| Used out of total (storage, quota) | Figure, percentage and bar | `CapacityFigures`, `CapacityMeter` |
| CPU and memory load | Label, percentage and bar | `MeterRow`, `loadColor` |
| Share of the maximum in a ranking | Thin bar in the accent colour | `Meter` |
| Trend over time | 2 dp line, fill at 18% or less | `SmoothLineGraph` |
| Parts per interval (blocked / allowed) | Stacked bars | `StackedBarChart` |

- A capacity bar uses the accent up to 85%, `warning` from 85% and `error` from 95%. CPU and memory keep their own thresholds (70% / 90%), because a busy processor is not a full disk.
- Bars and meters start at zero. The figure is always written next to the mark.
- Two series are never told apart by hue only: use position, a gap or a legend.
- Grid lines are few and use `border`. No 3D, no gradients on bars, no gauge dials.
- Selected-point tooltip: `inverseSurface` with `inverseOnSurface` text.

## States

| State | Pattern |
|---|---|
| First load | `LoadingScreen`: the outline of the panels, pulsing between 100% and 55% opacity in 900 ms |
| Refresh | Content stays; small progress in the top bar or on the card |
| Empty screen | `StateMessage`: icon, title, one sentence, one action if there is one |
| Empty section | One muted line (`PanelNote`) inside the panel |
| Error | `ErrorScreen`: icon on the `error` tint, title, the server's message, Retry |
| Offline | Same layout with neutral colours |
| No permission | One muted line in the panel, not an error |

- Missing data is `—`, never `0`.
- "Nothing here" and "could not read this" are always different texts.

## Number and date formats

Shared rules, so the same server reads the same way on both apps. They are targets: the differences noted in the parity audit are still open in the code.

| Topic | Rule | Audit note |
|---|---|---|
| Memory and disk | Unit chosen by size, one decimal (`29.0 TB`), not fixed MB | D09 |
| Dates | System medium format in the app language | D11 |
| Recent events (issues, activity) | Relative up to 7 days, then the date | D12 |
| Sorting names | Locale-aware, accents and case ignored | D13 |
| Percentages | Locale separator; no decimals in summaries, one decimal in details | D14 |
| 401 messages | Say what was rejected (key, password, token), same meaning on both apps | D16 |

## Platform mapping

| Concept | Android (Material 3) | iOS (SwiftUI, HIG) |
|---|---|---|
| Colours | `HomelabTheme` colour scheme, `StatusTone` | Named colours in the asset catalogue, light and dark variants |
| Panel | `Surface` with border | `RoundedRectangle(cornerRadius: 20, style: .continuous)` filled, 1 pt stroke |
| Tabular figures | `fontFeatureSettings = "tnum"` | `.monospacedDigit()` |
| Top bar | `TopAppBar`, transparent | `NavigationStack` with large title |
| Main navigation | `ShortNavigationBar` | `TabView` |
| Settings | Panels with section headers | `Form` or inset grouped `List` |
| Symbols | Material Icons, filled | SF Symbols, filled |
| Instance picker | `ExposedDropdownMenuBox` | `Menu` in the toolbar |
| Refresh | Button in the top bar | `.refreshable` and a toolbar button |
| Press | Scale 0.98 and ripple | System button style |
| Large text | sp units | Dynamic Type text styles |
| Reduced motion | System animation scale | `accessibilityReduceMotion`: replace movement with a fade |

Same: palette, meaning of colours, radii, panel anatomy, order of content, thresholds, texts. Different on purpose: navigation, controls, symbols, gestures, sheets.

## iOS implementation

Done in the 1.7.0 redesign: status colours and brand colour in `AppTheme.swift`, flat panels instead of glass on data surfaces (system bars keep the system material), capacity thresholds, status glyphs and state patterns, and the shared number and date rules. This section was the work plan for that redesign; it stays here as the checklist for any future platform port.
