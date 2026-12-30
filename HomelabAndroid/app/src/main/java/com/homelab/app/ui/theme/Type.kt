package com.homelab.app.ui.theme

import androidx.compose.material3.Typography
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp

// System font on both platforms. Tabular figures everywhere: values refresh in place and
// must not shift sideways. Nothing in the app goes below labelSmall (11sp).
private fun style(
    size: TextUnit,
    lineHeight: TextUnit,
    weight: FontWeight = FontWeight.Normal,
    tracking: TextUnit = 0.sp,
) = TextStyle(
    fontFamily = FontFamily.Default,
    fontWeight = weight,
    fontSize = size,
    lineHeight = lineHeight,
    letterSpacing = tracking,
    fontFeatureSettings = "tnum",
)

val Typography =
    Typography(
        displayLarge = style(48.sp, 56.sp, FontWeight.SemiBold, (-1).sp),
        displayMedium = style(40.sp, 48.sp, FontWeight.SemiBold, (-0.8).sp),
        displaySmall = style(34.sp, 40.sp, FontWeight.SemiBold, (-0.6).sp),
        headlineLarge = style(30.sp, 36.sp, FontWeight.SemiBold, (-0.5).sp),
        headlineMedium = style(26.sp, 32.sp, FontWeight.SemiBold, (-0.4).sp),
        headlineSmall = style(22.sp, 28.sp, FontWeight.SemiBold, (-0.3).sp),
        titleLarge = style(20.sp, 26.sp, FontWeight.SemiBold, (-0.2).sp),
        titleMedium = style(16.sp, 22.sp, FontWeight.SemiBold),
        titleSmall = style(14.sp, 20.sp, FontWeight.SemiBold),
        bodyLarge = style(16.sp, 24.sp),
        bodyMedium = style(14.sp, 20.sp),
        bodySmall = style(12.sp, 16.sp, tracking = 0.1.sp),
        labelLarge = style(14.sp, 20.sp, FontWeight.Medium),
        labelMedium = style(12.sp, 16.sp, FontWeight.Medium, 0.1.sp),
        labelSmall = style(11.sp, 16.sp, FontWeight.Medium, 0.2.sp),
    )
