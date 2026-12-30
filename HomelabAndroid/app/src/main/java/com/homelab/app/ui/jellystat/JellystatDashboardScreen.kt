package com.homelab.app.ui.jellystat

import android.content.res.Configuration
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.LocalMovies
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.Tv
import androidx.compose.material.icons.filled.VideoLibrary
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.VerticalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.jellystat.JellystatCountDuration
import com.homelab.app.data.remote.dto.jellystat.JellystatLibraryTypeViews
import com.homelab.app.data.remote.dto.jellystat.JellystatSeriesPoint
import com.homelab.app.data.remote.dto.jellystat.JellystatWatchSummary
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.IconTile
import com.homelab.app.ui.components.Meter
import com.homelab.app.ui.components.MetricTile
import com.homelab.app.ui.components.PanelRow
import com.homelab.app.ui.components.PanelRows
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.HomelabTheme
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.StatusBlue
import com.homelab.app.ui.theme.StatusPurple
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.trackColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import java.text.SimpleDateFormat
import java.util.Locale
import kotlin.math.min

@Composable
@OptIn(ExperimentalMaterial3Api::class)
fun JellystatDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: JellystatViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val selectedDays by viewModel.selectedDays.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()

    val accent = ServiceType.JELLYSTAT.primaryColor

    ServicePage(
        ServiceType.JELLYSTAT,
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_jellystat),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = { viewModel.fetchSummary(forceLoading = false) }) {
                        Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                    }
                },
                colors =
                    TopAppBarDefaults.topAppBarColors(
                        containerColor = Color.Transparent,
                        titleContentColor = MaterialTheme.colorScheme.onBackground,
                        navigationIconContentColor = MaterialTheme.colorScheme.onBackground,
                        actionIconContentColor = MaterialTheme.colorScheme.onBackground,
                    ),
            )
        },
    ) { paddingValues ->
        Box(
            modifier = Modifier.fillMaxSize(),
        ) {
            when (val state = uiState) {
                is UiState.Loading, UiState.Idle -> {
                    LoadingScreen(Modifier.padding(paddingValues))
                }

                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = { state.retryAction?.invoke() ?: viewModel.fetchSummary(forceLoading = true) },
                        modifier = Modifier.padding(paddingValues),
                    )
                }

                is UiState.Offline -> {
                    ErrorScreen(
                        message = "",
                        onRetry = { viewModel.fetchSummary(forceLoading = true) },
                        isOffline = true,
                        modifier = Modifier.padding(paddingValues),
                    )
                }

                is UiState.Success -> {
                    val summary = state.data
                    LazyColumn(
                        modifier =
                            Modifier
                                .fillMaxSize()
                                .padding(paddingValues),
                        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        if (instances.isNotEmpty()) {
                            item {
                                ServiceInstancePicker(
                                    instances = instances,
                                    selectedInstanceId = viewModel.instanceId,
                                    onInstanceSelected = { instance ->
                                        viewModel.setPreferredInstance(instance.id)
                                        onNavigateToInstance(instance.id)
                                    },
                                    label = stringResource(R.string.jellystat_instance_label),
                                )
                            }
                        }

                        item {
                            JellystatHeroCard(
                                summary = summary,
                                selectedDays = selectedDays,
                                isRefreshing = isRefreshing,
                                accent = accent,
                            )
                        }

                        item {
                            RangePicker(
                                selectedDays = selectedDays,
                                onSelectDays = viewModel::selectDays,
                            )
                        }

                        item {
                            StatsGrid(summary = summary, accent = accent)
                        }

                        item {
                            MediaBreakdownCard(summary = summary, accent = accent)
                        }

                        item {
                            TrendCard(summary = summary, accent = accent)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun JellystatHeroCard(
    summary: JellystatWatchSummary,
    selectedDays: Int,
    isRefreshing: Boolean,
    accent: Color,
) {
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(
            modifier =
                Modifier
                    .animateContentSize()
                    .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                IconTile(Icons.Default.VideoLibrary, tint = accent, size = 44.dp)

                Spacer(modifier = Modifier.width(10.dp))

                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = stringResource(R.string.jellystat_overview_title),
                        style = MaterialTheme.typography.titleMedium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = stringResource(R.string.jellystat_overview_subtitle),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }

                Tag(stringResource(R.string.jellystat_range_short, selectedDays))
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                HeroMetric(
                    modifier = Modifier.weight(1f),
                    icon = Icons.Default.Schedule,
                    label = stringResource(R.string.jellystat_watch_time),
                    value = formatHours(summary.totalHours),
                    iconTint = accent,
                )
                HeroMetric(
                    modifier = Modifier.weight(1f),
                    icon = Icons.Default.PlayArrow,
                    label = stringResource(R.string.jellystat_views),
                    value = formatInt(summary.totalViews),
                    iconTint = accent,
                )
            }

            if (isRefreshing) {
                LinearProgressIndicator(color = accent, modifier = Modifier.fillMaxWidth())
            }
        }
    }
}

@Composable
private fun HeroMetric(
    modifier: Modifier,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    value: String,
    iconTint: Color,
) = MetricTile(label = label, value = value, icon = icon, tint = iconTint, modifier = modifier)

@Composable
private fun RangePicker(
    selectedDays: Int,
    onSelectDays: (Int) -> Unit,
) {
    val ranges = listOf(7, 30, 90)
    SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
        ranges.forEachIndexed { index, days ->
            SegmentedButton(
                selected = days == selectedDays,
                onClick = { onSelectDays(days) },
                shape = SegmentedButtonDefaults.itemShape(index = index, count = ranges.size),
            ) {
                Text(stringResource(R.string.jellystat_range_short, days), maxLines = 1)
            }
        }
    }
}

@Composable
private fun StatsGrid(
    summary: JellystatWatchSummary,
    accent: Color,
) {
    val averageHours = if (summary.days > 0) summary.totalHours / summary.days else 0.0
    HomelabPanel(contentSpacing = 0.dp) {
        val rows =
            listOf(
                Triple(
                    stringResource(R.string.jellystat_top_library),
                    if (summary.topLibraryName == null) null else formatHours(summary.topLibraryHours),
                    summary.topLibraryName ?: stringResource(R.string.jellystat_no_activity),
                ) to Icons.Default.VideoLibrary,
                Triple(
                    stringResource(R.string.jellystat_active_days),
                    stringResource(R.string.jellystat_window_days, summary.days),
                    summary.activeDays.toString(),
                ) to Icons.Default.CalendarMonth,
                Triple(
                    stringResource(R.string.jellystat_avg_per_day),
                    stringResource(R.string.jellystat_average_watch_time),
                    formatHours(averageHours),
                ) to Icons.Default.Schedule,
            )
        PanelRows(rows) { (row, icon) ->
            PanelRow(
                title = row.first,
                detail = row.second,
                leading = { IconTile(icon, tint = accent) },
                trailing = {
                    Text(
                        text = row.third,
                        style = MaterialTheme.typography.titleMedium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.widthIn(max = 160.dp),
                    )
                },
            )
        }
    }
}

private data class MediaItem(
    val label: String,
    val value: Int,
    val color: Color,
    val icon: androidx.compose.ui.graphics.vector.ImageVector,
)

@Composable
private fun MediaBreakdownCard(
    summary: JellystatWatchSummary,
    accent: Color,
) {
    val values = summary.viewsByType
    val items =
        listOf(
            MediaItem(stringResource(R.string.jellystat_songs), values.audio, StatusPurple, Icons.Default.MusicNote),
            MediaItem(stringResource(R.string.jellystat_movies), values.movie, accent, Icons.Default.LocalMovies),
            MediaItem(stringResource(R.string.jellystat_episodes), values.series, StatusBlue, Icons.Default.Tv),
            MediaItem(
                stringResource(R.string.jellystat_other),
                values.other,
                MaterialTheme.colorScheme.outline,
                Icons.Default.VideoLibrary,
            ),
        )

    val total = values.totalViews.coerceAtLeast(1)

    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = stringResource(R.string.jellystat_media_type_breakdown),
                    style = MaterialTheme.typography.titleMedium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                Tag(formatInt(values.totalViews))
            }

            BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
                val compact = maxWidth < 390.dp
                if (compact) {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        MediaLegend(items = items, total = total)

                        Surface(
                            shape = TileShape,
                            color = MaterialTheme.colorScheme.surfaceContainer,
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            JellystatRingChart(
                                items = items,
                                total = total,
                                accent = accent,
                                modifier =
                                    Modifier
                                        .fillMaxWidth()
                                        .padding(vertical = 18.dp)
                                        .height(148.dp),
                            )
                        }
                    }
                } else {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(modifier = Modifier.weight(1.06f)) {
                            MediaLegend(items = items, total = total)
                        }

                        Surface(
                            shape = TileShape,
                            color = MaterialTheme.colorScheme.surfaceContainer,
                            modifier = Modifier.weight(0.94f),
                        ) {
                            JellystatRingChart(
                                items = items,
                                total = total,
                                accent = accent,
                                modifier =
                                    Modifier
                                        .fillMaxWidth()
                                        .padding(vertical = 12.dp)
                                        .height(164.dp),
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun MediaLegend(
    items: List<MediaItem>,
    total: Int,
) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        items.forEach { item ->
            val targetRatio = if (total == 0) 0f else item.value / total.toFloat()
            val animatedRatio by animateFloatAsState(
                targetValue = targetRatio.coerceIn(0f, 1f),
                animationSpec =
                    spring(
                        dampingRatio = Spring.DampingRatioNoBouncy,
                        stiffness = Spring.StiffnessVeryLow,
                    ),
                label = "media_ratio_${item.label}",
            )

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    IconTile(item.icon, tint = item.color, size = 28.dp)
                    Spacer(modifier = Modifier.width(8.dp))
                    Text(
                        text = item.label,
                        style = MaterialTheme.typography.titleSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    Text(
                        text = formatInt(item.value),
                        style = MaterialTheme.typography.titleSmall,
                        maxLines = 1,
                    )
                }
                Meter(animatedRatio, item.color)
            }
        }
    }
}

@Composable
private fun JellystatRingChart(
    items: List<MediaItem>,
    total: Int,
    accent: Color,
    modifier: Modifier = Modifier,
) {
    val reveal by animateFloatAsState(
        targetValue = 1f,
        animationSpec = spring(dampingRatio = Spring.DampingRatioMediumBouncy, stiffness = Spring.StiffnessLow),
        label = "jellystat_ring_reveal",
    )
    val trackColor = trackColor(isThemeDark())

    Box(modifier = modifier, contentAlignment = Alignment.Center) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val diameter = min(size.width, size.height) - 12.dp.toPx()
            val arcTopLeft = Offset((size.width - diameter) / 2f, (size.height - diameter) / 2f)
            val arcSize = Size(diameter, diameter)
            val stroke = Stroke(width = 12.dp.toPx())
            drawArc(
                color = trackColor,
                startAngle = -90f,
                sweepAngle = 360f,
                useCenter = false,
                topLeft = arcTopLeft,
                size = arcSize,
                style = stroke,
            )

            var start = -90f
            items.forEach { item ->
                if (item.value <= 0) return@forEach
                val sweep = (item.value.toFloat() / total.toFloat()) * 360f * reveal
                drawArc(
                    color = item.color,
                    startAngle = start,
                    sweepAngle = sweep,
                    useCenter = false,
                    topLeft = arcTopLeft,
                    size = arcSize,
                    style = stroke,
                )
                start += sweep
            }
        }

        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(
                text = formatInt(total),
                style = MaterialTheme.typography.titleLarge,
                maxLines = 1,
            )
            Text(
                text = stringResource(R.string.jellystat_views),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                textAlign = TextAlign.Center,
                modifier = Modifier.width(84.dp),
            )
        }
    }
}

@Composable
private fun TrendCard(
    summary: JellystatWatchSummary,
    accent: Color,
) {
    val recent = remember(summary.points) { summary.points.takeLast(8) }
    val maxHours = (recent.maxOfOrNull { it.totalDurationSeconds / 3600.0 } ?: 0.0).coerceAtLeast(1.0)
    val maxViews = recent.maxOfOrNull { it.totalViews }?.coerceAtLeast(1) ?: 1

    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = stringResource(R.string.jellystat_recent_trend),
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.weight(1f),
                )
                Tag(recent.size.toString())
            }

            if (recent.isEmpty()) {
                Text(
                    text = stringResource(R.string.jellystat_no_data_for_period),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            } else {
                recent.forEach { point ->
                    val hours = point.totalDurationSeconds / 3600.0
                    val hoursRatio = if (hours <= 0.0) 0f else (hours / maxHours).toFloat()
                    val viewsRatio = if (point.totalViews <= 0) 0f else point.totalViews.toFloat() / maxViews.toFloat()
                    val signalRatio = kotlin.math.max(hoursRatio, viewsRatio)
                    val targetRatio =
                        if (signalRatio <= 0f) {
                            0f
                        } else {
                            (0.16f + (kotlin.math.sqrt(signalRatio.toDouble()).toFloat() * 0.68f)).coerceAtMost(0.88f)
                        }
                    val animatedRatio by animateFloatAsState(
                        targetValue = targetRatio,
                        animationSpec = spring(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = Spring.StiffnessVeryLow),
                        label = "trend_${point.key}",
                    )

                    Surface(
                        shape = TileShape,
                        color = MaterialTheme.colorScheme.surfaceContainer,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                text = formatDateLabel(point.key),
                                style = MaterialTheme.typography.labelLarge,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                                modifier = Modifier.width(58.dp),
                            )
                            Spacer(modifier = Modifier.width(10.dp))
                            Meter(animatedRatio, accent, modifier = Modifier.weight(1f))
                            Spacer(modifier = Modifier.width(12.dp))
                            Column(horizontalAlignment = Alignment.End) {
                                Text(
                                    text = formatHours(hours),
                                    style = MaterialTheme.typography.titleSmall,
                                    maxLines = 1,
                                )
                                Text(
                                    text = stringResource(R.string.jellystat_views_suffix, point.totalViews),
                                    style = MaterialTheme.typography.labelMedium,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

private fun formatInt(value: Int): String =
    java.text.NumberFormat
        .getInstance()
        .format(value)

private fun formatHours(value: Double): String {
    if (value in 0.000001..0.999999) {
        val minutes = kotlin.math.floor(value * 60.0).toInt()
        if (minutes <= 0) return "<1m"
        return "${minutes}m"
    }
    return if (value >= 100.0) {
        String.format(Locale.getDefault(), "%.0fh", value)
    } else {
        String.format(Locale.getDefault(), "%.1fh", value)
    }
}

private fun formatDateLabel(raw: String): String {
    val parsePatterns = listOf("MMM dd, yyyy", "MMM d, yyyy", "yyyy-MM-dd", "yyyy/MM/dd")
    parsePatterns.forEach { pattern ->
        val parser = SimpleDateFormat(pattern, Locale.US)
        val date = parser.parse(raw) ?: return@forEach
        val out = SimpleDateFormat("MMM d", Locale.getDefault())
        return out.format(date)
    }
    return raw
}

private fun jellystatPreviewSummary(): JellystatWatchSummary {
    val points =
        listOf(
            JellystatSeriesPoint(
                key = "2026-03-14",
                totalViews = 9,
                totalDurationSeconds = 3.5 * 3600,
                breakdown =
                    mapOf(
                        "Movie" to JellystatCountDuration(count = 4, durationSeconds = 2.0 * 3600),
                        "Series" to JellystatCountDuration(count = 3, durationSeconds = 1.1 * 3600),
                        "Audio" to JellystatCountDuration(count = 2, durationSeconds = 0.4 * 3600),
                    ),
            ),
            JellystatSeriesPoint(
                key = "2026-03-15",
                totalViews = 6,
                totalDurationSeconds = 2.4 * 3600,
                breakdown =
                    mapOf(
                        "Movie" to JellystatCountDuration(count = 2, durationSeconds = 1.3 * 3600),
                        "Series" to JellystatCountDuration(count = 3, durationSeconds = 0.9 * 3600),
                        "Audio" to JellystatCountDuration(count = 1, durationSeconds = 0.2 * 3600),
                    ),
            ),
            JellystatSeriesPoint(
                key = "2026-03-16",
                totalViews = 4,
                totalDurationSeconds = 1.6 * 3600,
                breakdown =
                    mapOf(
                        "Movie" to JellystatCountDuration(count = 1, durationSeconds = 0.6 * 3600),
                        "Series" to JellystatCountDuration(count = 2, durationSeconds = 0.8 * 3600),
                        "Audio" to JellystatCountDuration(count = 1, durationSeconds = 0.2 * 3600),
                    ),
            ),
        )

    return JellystatWatchSummary(
        days = 30,
        totalHours = points.sumOf { it.totalDurationSeconds } / 3600.0,
        totalViews = 42,
        activeDays = 12,
        topLibraryName = "Movie",
        topLibraryHours = 14.2,
        viewsByType = JellystatLibraryTypeViews(audio = 8, movie = 20, series = 12, other = 2),
        points = points,
    )
}

@Preview(name = "Jellystat Cards Light", showBackground = true, widthDp = 420)
@Preview(
    name = "Jellystat Cards Dark",
    showBackground = true,
    widthDp = 420,
    uiMode = Configuration.UI_MODE_NIGHT_YES,
)
@Composable
private fun JellystatCardsPreview() {
    HomelabTheme(dynamicColor = false) {
        val accent = ServiceType.JELLYSTAT.primaryColor
        val summary = jellystatPreviewSummary()
        Column(
            modifier =
                Modifier
                    .fillMaxSize()
                    .padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            JellystatHeroCard(
                summary = summary,
                selectedDays = 30,
                isRefreshing = false,
                accent = accent,
            )
            RangePicker(
                selectedDays = 30,
                onSelectDays = {},
            )
            StatsGrid(summary = summary, accent = accent)
            MediaBreakdownCard(summary = summary, accent = accent)
            TrendCard(summary = summary, accent = accent)
        }
    }
}
