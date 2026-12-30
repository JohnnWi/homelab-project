package com.homelab.app.ui.theme

import android.os.Build
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext

private val DarkColorScheme =
    darkColorScheme(
        primary = DarkPalette.brand,
        onPrimary = Color(0xFF00382E),
        primaryContainer = Color(0xFF0B4A3E),
        onPrimaryContainer = Color(0xFFB9F0E1),
        inversePrimary = LightPalette.brand,
        secondary = Color(0xFFA8C8DB),
        onSecondary = Color(0xFF10303F),
        secondaryContainer = Color(0xFF24404F),
        onSecondaryContainer = Color(0xFFD3E4EE),
        tertiary = Color(0xFFBAC4FF),
        onTertiary = Color(0xFF1F2A66),
        tertiaryContainer = Color(0xFF323C78),
        onTertiaryContainer = Color(0xFFE2E5FC),
        error = DarkPalette.error,
        onError = Color(0xFF4A0A0C),
        errorContainer = Color(0xFF5E1A1C),
        onErrorContainer = Color(0xFFFFDAD7),
        background = DarkPalette.background,
        onBackground = DarkPalette.text,
        surface = DarkPalette.background,
        onSurface = DarkPalette.text,
        surfaceVariant = DarkPalette.surfaceHigh,
        onSurfaceVariant = DarkPalette.textMuted,
        surfaceTint = DarkPalette.brand,
        inverseSurface = DarkPalette.text,
        inverseOnSurface = DarkPalette.panel,
        outline = DarkPalette.outline,
        outlineVariant = DarkPalette.border,
        surfaceBright = DarkPalette.surfaceHighest,
        surfaceDim = DarkPalette.background,
        surfaceContainerLowest = Color(0xFF080D0F),
        surfaceContainerLow = DarkPalette.panel,
        surfaceContainer = DarkPalette.panelRaised,
        surfaceContainerHigh = DarkPalette.surfaceHigh,
        surfaceContainerHighest = DarkPalette.surfaceHighest,
    )

private val LightColorScheme =
    lightColorScheme(
        primary = LightPalette.brand,
        onPrimary = Color.White,
        primaryContainer = Color(0xFFB9F0E1),
        onPrimaryContainer = Color(0xFF00382E),
        inversePrimary = DarkPalette.brand,
        secondary = Color(0xFF40627A),
        onSecondary = Color.White,
        secondaryContainer = Color(0xFFD3E4EE),
        onSecondaryContainer = Color(0xFF0F2B3B),
        tertiary = Color(0xFF4F5BA6),
        onTertiary = Color.White,
        tertiaryContainer = Color(0xFFE2E5FC),
        onTertiaryContainer = Color(0xFF1C2560),
        error = LightPalette.error,
        onError = Color.White,
        errorContainer = Color(0xFFFBE1E0),
        onErrorContainer = Color(0xFF5C1014),
        background = LightPalette.background,
        onBackground = LightPalette.text,
        surface = LightPalette.background,
        onSurface = LightPalette.text,
        surfaceVariant = LightPalette.surfaceHigh,
        onSurfaceVariant = LightPalette.textMuted,
        surfaceTint = LightPalette.brand,
        inverseSurface = DarkPalette.surfaceHigh,
        inverseOnSurface = DarkPalette.text,
        outline = LightPalette.outline,
        outlineVariant = LightPalette.border,
        surfaceBright = LightPalette.panel,
        surfaceDim = LightPalette.surfaceHighest,
        surfaceContainerLowest = LightPalette.panel,
        surfaceContainerLow = LightPalette.panel,
        surfaceContainer = LightPalette.panelRaised,
        surfaceContainerHigh = LightPalette.surfaceHigh,
        surfaceContainerHighest = LightPalette.surfaceHighest,
    )

@Composable
fun HomelabTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    // Off by default: status and service colours are tuned against the Homelab surfaces,
    // and a wallpaper palette can sit right next to (or on top of) a status colour.
    dynamicColor: Boolean = false,
    content: @Composable () -> Unit,
) {
    val colorScheme =
        when {
            dynamicColor && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> {
                val context = LocalContext.current
                if (darkTheme) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
            }
            darkTheme -> DarkColorScheme
            else -> LightColorScheme
        }

    MaterialTheme(
        colorScheme = colorScheme,
        typography = Typography,
        shapes = Shapes,
        content = content,
    )
}
