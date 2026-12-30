package com.homelab.app.ui.theme

import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.ui.graphics.Color

/**
 * Raw palette. Values are documented in docs/design-system.md and shared with iOS:
 * change them there and on both platforms together. Screens never read these directly,
 * they go through MaterialTheme.colorScheme, [StatusTone] or the helpers in Surfaces.kt.
 */
internal object LightPalette {
    val background = Color(0xFFF2F5F6)
    val panel = Color(0xFFFFFFFF)
    val panelRaised = Color(0xFFF7F9FA)
    val surfaceHigh = Color(0xFFE9EEF0)
    val surfaceHighest = Color(0xFFDDE4E7)
    val border = Color(0xFFDCE4E7)
    val outline = Color(0xFF6E7F87)
    val text = Color(0xFF101A1E)
    val textMuted = Color(0xFF4A5B63)
    val brand = Color(0xFF007562)

    val ok = Color(0xFF15702F)
    val warning = Color(0xFF8A5B00)
    val error = Color(0xFFBA2026)
    val info = Color(0xFF0A62C4)
    val unknown = Color(0xFF56676F)
    val violet = Color(0xFF6B4BC9)
}

internal object DarkPalette {
    val background = Color(0xFF0B1215)
    val panel = Color(0xFF131C20)
    val panelRaised = Color(0xFF182327)
    val surfaceHigh = Color(0xFF1F2C31)
    val surfaceHighest = Color(0xFF28373D)
    val border = Color(0xFF26343A)
    val outline = Color(0xFF74878F)
    val text = Color(0xFFE4ECEE)
    val textMuted = Color(0xFFA2B3BA)
    val brand = Color(0xFF2FD6B0)

    val ok = Color(0xFF4CC764)
    val warning = Color(0xFFE5B045)
    val error = Color(0xFFFF8A82)
    val info = Color(0xFF6CB2FF)
    val unknown = Color(0xFF9FB0B7)
    val violet = Color(0xFFB79CFF)
}

/** The only meanings a status colour may carry. Always pair it with a label or an icon. */
enum class StatusTone { Ok, Warning, Error, Info, Unknown }

val StatusTone.color: Color
    @Composable
    @ReadOnlyComposable
    get() =
        if (isThemeDark()) {
            when (this) {
                StatusTone.Ok -> DarkPalette.ok
                StatusTone.Warning -> DarkPalette.warning
                StatusTone.Error -> DarkPalette.error
                StatusTone.Info -> DarkPalette.info
                StatusTone.Unknown -> DarkPalette.unknown
            }
        } else {
            when (this) {
                StatusTone.Ok -> LightPalette.ok
                StatusTone.Warning -> LightPalette.warning
                StatusTone.Error -> LightPalette.error
                StatusTone.Info -> LightPalette.info
                StatusTone.Unknown -> LightPalette.unknown
            }
        }

/** Tint behind a badge or an icon of the same tone. */
val StatusTone.containerColor: Color
    @Composable
    @ReadOnlyComposable
    get() = color.copy(alpha = if (isThemeDark()) 0.16f else 0.12f)

// Colour names used across the service screens. They follow the theme chosen in the app,
// not the system one, so a forced light or dark theme keeps readable status colours.
val StatusGreen: Color
    @Composable
    @ReadOnlyComposable
    get() = StatusTone.Ok.color

val StatusRed: Color
    @Composable
    @ReadOnlyComposable
    get() = StatusTone.Error.color

val StatusOrange: Color
    @Composable
    @ReadOnlyComposable
    get() = StatusTone.Warning.color

val StatusBlue: Color
    @Composable
    @ReadOnlyComposable
    get() = StatusTone.Info.color

val StatusGray: Color
    @Composable
    @ReadOnlyComposable
    get() = StatusTone.Unknown.color

/** Categorical only (a data series, a resource type): it carries no status meaning. */
val StatusPurple: Color
    @Composable
    @ReadOnlyComposable
    get() = if (isThemeDark()) DarkPalette.violet else LightPalette.violet
