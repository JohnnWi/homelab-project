package com.homelab.app.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.trackColor
import com.homelab.app.ui.components.CapacityMeter
import com.homelab.app.ui.components.Meter
import com.homelab.app.ui.components.MeterRow
import com.homelab.app.ui.components.capacityColor
import com.homelab.app.ui.components.loadColor
import java.util.Locale
import androidx.compose.ui.text.style.TextOverflow

const val METER_WARNING = 0.85f
const val METER_CRITICAL = 0.95f

/** Accent in the normal range, then warning and error: colour appears when it is worth a look. */
@Composable
fun capacityColor(fraction: Float, accent: Color): Color = when {
    fraction >= METER_CRITICAL -> StatusTone.Error.color
    fraction >= METER_WARNING -> StatusTone.Warning.color
    else -> accent
}

/** [Meter] of something that fills up (storage, quota): the colour follows [capacityColor]. */
@Composable
fun CapacityMeter(
    fraction: Float,
    modifier: Modifier = Modifier,
    accent: Color = MaterialTheme.colorScheme.primary
) = Meter(fraction, capacityColor(fraction, accent), modifier)

/** Horizontal gauge from zero to full. The figure is always written next to it by the caller. */
@Composable
fun Meter(fraction: Float, fill: Color, modifier: Modifier = Modifier, height: Dp = 8.dp) {
    val value = if (fraction.isFinite()) fraction.coerceIn(0f, 1f) else 0f
    val track = trackColor(isThemeDark())
    Canvas(
        modifier = modifier
            .fillMaxWidth()
            .height(height)
            .semantics { progressBarRangeInfo = ProgressBarRangeInfo(value, 0f..1f) }
    ) {
        val radius = CornerRadius(size.height / 2f)
        drawRoundRect(track, cornerRadius = radius)
        if (value > 0f) {
            drawRoundRect(fill, size = Size((size.width * value).coerceAtLeast(size.height), size.height), cornerRadius = radius)
        }
    }
}

/** Used of total with the percentage and the meter below; an unknown [fraction] leaves both out. */
@Composable
fun CapacityFigures(used: String, total: String, fraction: Float?, accent: Color, modifier: Modifier = Modifier) {
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(Spacing.m)) {
        Row(modifier = Modifier.fillMaxWidth()) {
            Text(used, style = MaterialTheme.typography.headlineSmall, modifier = Modifier.alignByBaseline())
            Text(
                text = " / $total",
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.weight(1f).alignByBaseline()
            )
            if (fraction != null) {
                Text(
                    text = "${(fraction.coerceIn(0f, 1f) * 100).toInt()}%",
                    style = MaterialTheme.typography.titleMedium,
                    color = capacityColor(fraction, MaterialTheme.colorScheme.onSurface),
                    modifier = Modifier.alignByBaseline()
                )
            }
        }
        if (fraction != null) CapacityMeter(fraction, accent = accent)
    }
}

/** One lamp per instance, in list order: a problem has a position, not only a count. */
@Composable
fun StatusRail(
    tones: List<StatusTone>,
    description: String,
    modifier: Modifier = Modifier,
    height: Dp = 20.dp
) {
    val colors = tones.map { it.color }
    Canvas(
        modifier = modifier
            .fillMaxWidth()
            .height(height)
            .semantics { contentDescription = description }
    ) {
        if (colors.isEmpty()) return@Canvas
        val gap = (size.width / colors.size * 0.3f).coerceAtMost(4.dp.toPx())
        val lamp = (size.width - gap * (colors.size - 1)) / colors.size
        val radius = CornerRadius(minOf(lamp / 2f, 4.dp.toPx()))
        colors.forEachIndexed { index, color ->
            // Anything that is not healthy is taller, so it stands out in greyscale too.
            val lampHeight = if (tones[index] == StatusTone.Ok) size.height * 0.6f else size.height
            drawRoundRect(
                color = color,
                topLeft = Offset(index * (lamp + gap), size.height - lampHeight),
                size = Size(lamp, lampHeight),
                cornerRadius = radius
            )
        }
    }
}

/** CPU and memory run hot earlier than a disk fills up: warning at 70%, error at 90%. */
@Composable
fun loadColor(fraction: Float, accent: Color): Color = when {
    fraction >= 0.9f -> StatusTone.Error.color
    fraction >= 0.7f -> StatusTone.Warning.color
    else -> accent
}

/** Label, optional detail and percentage above a thin meter. The figure turns colour only past a threshold. */
@Composable
fun MeterRow(
    label: String,
    percent: Double,
    modifier: Modifier = Modifier,
    detail: String? = null,
    accent: Color = MaterialTheme.colorScheme.primary,
    capacity: Boolean = false,
    decimals: Int = 0
) {
    val fraction = (percent / 100.0).toFloat().takeIf { it.isFinite() } ?: 0f
    val onSurface = MaterialTheme.colorScheme.onSurface
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s), verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = label,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f)
            )
            if (detail != null) {
                Text(detail, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Text(
                text = String.format(Locale.getDefault(), "%.${decimals}f%%", percent),
                style = MaterialTheme.typography.labelMedium,
                color = if (capacity) capacityColor(fraction, onSurface) else loadColor(fraction, onSurface)
            )
        }
        Meter(fraction, if (capacity) capacityColor(fraction, accent) else loadColor(fraction, accent), height = 6.dp)
    }
}
