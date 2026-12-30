package com.homelab.app.ui.theme

import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver

// Shared by every service screen, so that Portainer, Pi-hole and Proxmox sit on the same
// surfaces and only the accent changes. Plain functions: callers can use them in remember {}.

fun panelColor(isDark: Boolean): Color = if (isDark) DarkPalette.panel else LightPalette.panel

/** Tiles and rows placed inside a panel. */
fun panelRaisedColor(isDark: Boolean): Color = if (isDark) DarkPalette.panelRaised else LightPalette.panelRaised

fun panelBorderColor(isDark: Boolean): Color = if (isDark) DarkPalette.border else LightPalette.border

/** The empty part of a meter or a bar. */
fun trackColor(isDark: Boolean): Color = if (isDark) DarkPalette.surfaceHighest else LightPalette.surfaceHigh

/** Panel with a trace of the service accent: enough to place the screen, not to colour it. */
fun servicePanelColor(
    isDark: Boolean,
    accent: Color,
): Color = accent.copy(alpha = if (isDark) 0.04f else 0.02f).compositeOver(panelColor(isDark))

/** Opaque page background with a short wash of the service accent under the top bar. */
fun servicePageBrush(
    isDark: Boolean,
    accent: Color,
): Brush {
    val base = if (isDark) DarkPalette.background else LightPalette.background
    return Brush.verticalGradient(
        0f to accent.copy(alpha = if (isDark) 0.08f else 0.05f).compositeOver(base),
        0.35f to base,
        1f to base,
    )
}
