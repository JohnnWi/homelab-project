package com.homelab.app.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp

/**
 * One bar per interval: [part] (e.g. blocked) stands on the baseline, the rest of [total] on top.
 * A hairline of surface keeps the two series apart without relying on their hue.
 */
@Composable
fun StackedBarChart(
    total: List<Int>,
    part: List<Int>,
    restColor: Color,
    partColor: Color,
    modifier: Modifier = Modifier,
) {
    val baseline = MaterialTheme.colorScheme.outlineVariant
    val maxValue = maxOf(total.maxOrNull() ?: 0, 1)
    Canvas(modifier = modifier) {
        if (total.isEmpty()) return@Canvas
        val slot = size.width / total.size
        val gap = (slot * 0.3f).coerceAtMost(4.dp.toPx())
        val barWidth = slot - gap
        val radius = CornerRadius(minOf(barWidth / 2f, 3.dp.toPx()))
        val line = 1.dp.toPx()
        val separator = 1.5.dp.toPx()
        val plotHeight = size.height - line

        total.forEachIndexed { index, value ->
            val partValue = (part.getOrNull(index) ?: 0).coerceIn(0, value.coerceAtLeast(0))
            val barHeight = plotHeight * value.coerceAtLeast(0) / maxValue
            val partHeight = plotHeight * partValue / maxValue
            val x = index * slot + gap / 2f
            val restHeight = barHeight - partHeight - if (partHeight > 0f) separator else 0f
            if (restHeight > 0f) {
                drawRoundRect(restColor, Offset(x, plotHeight - barHeight), Size(barWidth, restHeight), radius)
            }
            if (partHeight > 0f) {
                drawRoundRect(partColor, Offset(x, plotHeight - partHeight), Size(barWidth, partHeight), radius)
            }
        }
        drawRect(baseline, Offset(0f, plotHeight), Size(size.width, line))
    }
}
