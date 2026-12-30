package com.homelab.app.ui.beszel

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.homelab.app.R
import com.homelab.app.data.remote.dto.beszel.BeszelNetworkInterface
import com.homelab.app.data.remote.dto.beszel.BeszelRecordStats
import com.homelab.app.data.remote.dto.beszel.BeszelSmartDevice
import com.homelab.app.ui.components.Meter
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.StatusBlue
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.StatusPurple
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ResourceFormatters
import com.homelab.app.util.ServiceType

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun BottomSheetScaffold(
    onDismiss: () -> Unit,
    content: @Composable ColumnScope.() -> Unit,
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)

    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = sheetState) {
        Column(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp, vertical = 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
            content = content,
        )
    }
}

@Composable
private fun MetricHistoryBlock(
    data: List<Double>,
    accent: Color,
    unitFormatter: (Double) -> String,
    valueLabel: String,
    secondaryData: List<Double>? = null,
    secondaryColor: Color = StatusBlue,
    primaryLegend: String? = null,
    secondaryLegend: String? = null,
    primaryLabelFormatter: ((Double) -> String)? = null,
    secondaryLabelFormatter: ((Double) -> String)? = null,
) {
    val hasSecondarySeries = secondaryData != null && data.size == secondaryData.size
    val showDualLegend = hasSecondarySeries && primaryLegend != null && secondaryLegend != null
    val selectedIndex = remember { mutableStateOf<Int?>(null) }
    val min = data.minOrNull()
    val avg = if (data.isNotEmpty()) data.sum() / data.size else null

    if (data.size >= 2 && (secondaryData == null || hasSecondarySeries)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            val leftParts =
                buildList {
                    min?.let { add("Min: ${unitFormatter(it)}") }
                    avg?.let { add("Avg: ${unitFormatter(it)}") }
                }
            if (leftParts.isNotEmpty()) {
                Text(
                    text = leftParts.joinToString("   "),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }

        SmoothLineGraph(
            data = data,
            graphColor = accent,
            secondaryData = secondaryData.takeIf { hasSecondarySeries },
            secondaryColor = secondaryColor,
            enableScrub = true,
            selectedIndex = selectedIndex.value,
            onSelectedIndexChange = { selectedIndex.value = it },
            labelFormatter =
                primaryLabelFormatter ?: { value ->
                    if (showDualLegend) {
                        "$primaryLegend: ${unitFormatter(value)}"
                    } else {
                        "$valueLabel: ${unitFormatter(value)}"
                    }
                },
            secondaryLabelFormatter =
                secondaryLabelFormatter ?: if (showDualLegend) {
                    { value -> "$secondaryLegend: ${unitFormatter(value)}" }
                } else {
                    null
                },
        )

        if (showDualLegend) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(16.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(8.dp).background(accent, CircleShape))
                    Text(
                        text = primaryLegend,
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(8.dp).background(secondaryColor, CircleShape))
                    Text(
                        text = secondaryLegend,
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }

        Text(
            text = stringResource(R.string.beszel_time_axis_hint),
            style = MaterialTheme.typography.labelSmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    } else {
        // No-op: background update info removed.
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ExtraMetricDetailsSheet(
    metric: ExtraMetricType,
    history: List<BeszelRecordStats>,
    onDismiss: () -> Unit,
) {
    BottomSheetScaffold(onDismiss = onDismiss) {
        val title =
            when (metric) {
                ExtraMetricType.TEMPERATURE -> stringResource(R.string.beszel_temps)
                ExtraMetricType.LOAD -> stringResource(R.string.beszel_load_avg)
                ExtraMetricType.NETWORK -> stringResource(R.string.beszel_network_io)
                ExtraMetricType.DISK -> stringResource(R.string.beszel_disk_io)
                ExtraMetricType.BATTERY -> stringResource(R.string.beszel_battery)
                ExtraMetricType.SWAP -> stringResource(R.string.beszel_swap_usage)
            }

        val data: List<Double>
        val secondaryData: List<Double>?

        when (metric) {
            ExtraMetricType.TEMPERATURE -> {
                data = history.mapNotNull { it.maxTempCelsius }
                secondaryData = null
            }
            ExtraMetricType.LOAD -> {
                data = history.mapNotNull { it.loadAvgValues.firstOrNull() }
                val load5 = history.mapNotNull { it.loadAvgValues.getOrNull(1) }
                secondaryData = if (load5.size == data.size) load5 else null
            }
            ExtraMetricType.NETWORK -> {
                val rxSeries = history.mapNotNull { it.bandwidthDownBytesPerSec }
                val txSeries = history.mapNotNull { it.bandwidthUpBytesPerSec }
                data = rxSeries
                secondaryData = if (rxSeries.size == txSeries.size) txSeries else null
            }
            ExtraMetricType.DISK -> {
                val readSeries = history.mapNotNull { it.diskReadBytesPerSec }
                val writeSeries = history.mapNotNull { it.diskWriteBytesPerSec }
                data = readSeries
                secondaryData = if (readSeries.size == writeSeries.size) writeSeries else null
            }
            ExtraMetricType.BATTERY -> {
                data = history.mapNotNull { it.batteryLevel?.toDouble() }
                secondaryData = null
            }
            ExtraMetricType.SWAP -> {
                data = history.mapNotNull { it.swapUsedGb }
                secondaryData = null
            }
        }

        val accent =
            when (metric) {
                ExtraMetricType.TEMPERATURE -> StatusBlue
                ExtraMetricType.LOAD -> ServiceType.BESZEL.primaryColor
                ExtraMetricType.NETWORK -> StatusPurple
                ExtraMetricType.DISK -> StatusBlue
                ExtraMetricType.BATTERY -> StatusGreen
                ExtraMetricType.SWAP -> StatusBlue
            }

        val unitFormatter: (Double) -> String =
            when (metric) {
                ExtraMetricType.TEMPERATURE -> { v -> String.format("%.1f°C", v) }
                ExtraMetricType.LOAD -> { v -> String.format("%.2f", v) }
                ExtraMetricType.NETWORK -> { v -> formatNetRateBytesPerSec(v) }
                ExtraMetricType.DISK -> { v -> formatNetRateBytesPerSec(v) }
                ExtraMetricType.BATTERY -> { v -> ResourceFormatters.formatPercent(v) }
                ExtraMetricType.SWAP -> { v -> formatGB(v) }
            }
        val secondaryColor =
            when (metric) {
                ExtraMetricType.NETWORK -> StatusBlue
                ExtraMetricType.DISK -> StatusPurple
                ExtraMetricType.LOAD -> StatusBlue
                else -> StatusBlue
            }

        val valueLabel: String =
            when (metric) {
                ExtraMetricType.TEMPERATURE -> stringResource(R.string.beszel_temps)
                ExtraMetricType.LOAD -> stringResource(R.string.beszel_load_avg)
                ExtraMetricType.NETWORK -> stringResource(R.string.beszel_network_io)
                ExtraMetricType.DISK -> stringResource(R.string.beszel_disk_io)
                ExtraMetricType.BATTERY -> stringResource(R.string.beszel_battery)
                ExtraMetricType.SWAP -> stringResource(R.string.beszel_swap)
            }

        val latest = history.lastOrNull()
        val primaryLegend =
            when (metric) {
                ExtraMetricType.NETWORK -> stringResource(R.string.beszel_download)
                ExtraMetricType.DISK -> stringResource(R.string.beszel_read)
                ExtraMetricType.LOAD -> "1 min"
                else -> null
            }
        val secondaryLegend =
            when (metric) {
                ExtraMetricType.NETWORK -> stringResource(R.string.beszel_upload)
                ExtraMetricType.DISK -> stringResource(R.string.beszel_write)
                ExtraMetricType.LOAD -> "5 min"
                else -> null
            }

        Text(text = title, style = MaterialTheme.typography.titleLarge)
        MetricHistoryBlock(
            data = data,
            accent = accent,
            unitFormatter = unitFormatter,
            valueLabel = valueLabel,
            secondaryData = secondaryData,
            secondaryColor = secondaryColor,
            primaryLegend = primaryLegend,
            secondaryLegend = secondaryLegend,
        )

        when (metric) {
            ExtraMetricType.TEMPERATURE -> {
                val sensors =
                    latest
                        ?.temperatureSensors
                        .orEmpty()
                        .entries
                        .sortedByDescending { it.value }
                if (sensors.isNotEmpty()) {
                    DetailSectionTitle(stringResource(R.string.beszel_temp_sensors))
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        sensors.forEach { (name, value) ->
                            DetailStatRow(name, String.format("%.1f°C", value))
                        }
                    }
                }
            }

            ExtraMetricType.LOAD -> {
                val loadValues = latest?.loadAvgValues.orEmpty()
                if (loadValues.isNotEmpty()) {
                    DetailSectionTitle(stringResource(R.string.beszel_load_avg))
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        loadValues.getOrNull(0)?.let { DetailStatRow("1 min", String.format("%.2f", it)) }
                        loadValues.getOrNull(1)?.let { DetailStatRow("5 min", String.format("%.2f", it)) }
                        loadValues.getOrNull(2)?.let { DetailStatRow("15 min", String.format("%.2f", it)) }
                    }
                }
            }

            ExtraMetricType.NETWORK -> {
                val interfaces =
                    latest
                        ?.networkInterfaces
                        .orEmpty()
                        .toList()
                        .sortedBy { it.first }
                if (interfaces.isNotEmpty()) {
                    DetailSectionTitle(stringResource(R.string.beszel_network_interfaces))
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        interfaces.forEach { (name, snapshot) ->
                            NetworkInterfaceRow(name = name, snapshot = snapshot)
                        }
                    }
                }
            }

            else -> Unit
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun CpuDetailsSheet(
    history: List<BeszelRecordStats>,
    onDismiss: () -> Unit,
) {
    val series = history.mapNotNull { it.cpu }
    val latest = history.lastOrNull()
    val breakdownLabels =
        listOf(
            stringResource(R.string.beszel_cpu_user),
            stringResource(R.string.beszel_cpu_system),
            stringResource(R.string.beszel_cpu_nice),
            stringResource(R.string.beszel_cpu_wait),
            stringResource(R.string.beszel_cpu_idle),
        )

    BottomSheetScaffold(onDismiss = onDismiss) {
        Text(
            text = stringResource(R.string.beszel_cpu),
            style = MaterialTheme.typography.titleLarge,
        )
        MetricHistoryBlock(
            data = series,
            accent = ServiceType.BESZEL.primaryColor,
            unitFormatter = { value -> ResourceFormatters.formatPercent(value) },
            valueLabel = stringResource(R.string.beszel_cpu),
        )

        val breakdown = latest?.cpuBreakdownValues.orEmpty()
        if (breakdown.isNotEmpty()) {
            DetailSectionTitle(stringResource(R.string.beszel_cpu_breakdown))
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                breakdown.forEachIndexed { index, value ->
                    MetricProgressRow(
                        label = breakdownLabels.getOrElse(index) { "${stringResource(R.string.beszel_cpu)} ${index + 1}" },
                        value = value,
                        accent = if (index == breakdown.lastIndex) StatusPurple else ServiceType.BESZEL.primaryColor,
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun DiskFsDetailsSheet(
    drive: DiskFsUsage,
    history: List<BeszelRecordStats>,
    onDismiss: () -> Unit,
) {
    // Build usage history for this filesystem (percentage used)
    val data =
        if (drive.label == "root") {
            history.mapNotNull { stats ->
                val total = stats.dValue
                val used = stats.duValue
                if (total <= 0.0) return@mapNotNull null
                (used / total * 100.0).coerceIn(0.0, 100.0)
            }
        } else {
            history.mapNotNull { stats ->
                val entry = stats.efs?.get(drive.label) ?: return@mapNotNull null
                val total = entry.d ?: return@mapNotNull null
                val used = entry.du ?: return@mapNotNull null
                if (total <= 0.0) return@mapNotNull null
                (used / total * 100.0).coerceIn(0.0, 100.0)
            }
        }
    val readData =
        if (drive.label == "root") {
            history.mapNotNull { stats -> stats.diskReadBytesPerSec }
        } else {
            history.mapNotNull { stats ->
                stats.efs?.get(drive.label)?.readBytesPerSec
            }
        }
    val writeData =
        if (drive.label == "root") {
            history.mapNotNull { stats -> stats.diskWriteBytesPerSec }
        } else {
            history.mapNotNull { stats ->
                stats.efs?.get(drive.label)?.writeBytesPerSec
            }
        }

    val readLabel = stringResource(R.string.beszel_read)
    val writeLabel = stringResource(R.string.beszel_write)

    BottomSheetScaffold(onDismiss = onDismiss) {
        Text(
            text = stringResource(R.string.beszel_disk) + " • ${drive.label}",
            style = MaterialTheme.typography.titleLarge,
        )
        Text(
            text = "${formatGB(drive.usedGb)} / ${formatGB(drive.totalGb)}",
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        MetricHistoryBlock(
            data = data,
            accent = StatusBlue,
            unitFormatter = { value -> ResourceFormatters.formatPercent(value) },
            valueLabel = drive.label,
        )

        if (readData.isNotEmpty() && readData.size == writeData.size) {
            DetailSectionTitle(stringResource(R.string.beszel_disk_io))
            MetricHistoryBlock(
                data = readData,
                accent = StatusBlue,
                unitFormatter = { value -> formatNetRateBytesPerSec(value) },
                valueLabel = stringResource(R.string.beszel_disk_io),
                secondaryData = writeData,
                secondaryColor = StatusPurple,
                primaryLegend = readLabel,
                secondaryLegend = writeLabel,
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun GpuDetailsSheet(
    metric: GpuMetricType,
    gpuKey: String,
    history: List<BeszelRecordStats>,
    onDismiss: () -> Unit,
) {
    val latestGpu = history.lastOrNull()?.g?.get(gpuKey)

    val title: String
    val series: List<Double>
    val accent: Color
    val formatter: (Double) -> String

    when (metric) {
        GpuMetricType.USAGE -> {
            title = stringResource(R.string.beszel_gpu_usage_label_full)
            series = history.mapNotNull { it.gpuUsagePercent(gpuKey) }.takeLast(240)
            accent = ServiceType.BESZEL.primaryColor
            formatter = { v: Double -> ResourceFormatters.formatPercent(v) }
        }
        GpuMetricType.POWER -> {
            title = stringResource(R.string.beszel_gpu_power_label_full)
            series = history.mapNotNull { it.gpuPowerWatts(gpuKey) }.takeLast(240)
            accent = StatusPurple
            formatter = { v: Double -> String.format("%.1f W", v) }
        }
        GpuMetricType.VRAM -> {
            title = stringResource(R.string.beszel_gpu_vram_label_full)
            series = history.mapNotNull { it.gpuVramPercent(gpuKey) }.takeLast(240)
            accent = StatusBlue
            formatter = { v: Double -> ResourceFormatters.formatPercent(v) }
        }
    }

    BottomSheetScaffold(onDismiss = onDismiss) {
        Text(text = title, style = MaterialTheme.typography.titleLarge)

        latestGpu?.let { gpu ->
            Text(
                text = gpu.n,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }

        MetricHistoryBlock(
            data = series,
            accent = accent,
            unitFormatter = formatter,
            valueLabel = title,
            primaryLabelFormatter = formatter,
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun SmartDetailsSheet(
    device: BeszelSmartDevice,
    onDismiss: () -> Unit,
) {
    BottomSheetScaffold(onDismiss = onDismiss) {
        Text(
            text = stringResource(R.string.beszel_smart_title_device, device.device ?: device.model ?: ""),
            style = MaterialTheme.typography.titleLarge,
        )

        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            device.model?.let {
                Text(
                    text = it,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                device.capacityBytes?.let {
                    Text(
                        text = formatBytes(it.toDouble()),
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                device.type?.let {
                    Text(
                        text = it,
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                device.temperatureCelsius?.let {
                    Text(
                        text = String.format("%.0f°C", it),
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }

        Text(
            text = stringResource(R.string.beszel_smart_attributes_title),
            style = MaterialTheme.typography.titleSmall,
        )

        if (device.attributes.isNotEmpty()) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                device.attributes.forEach { attr ->
                    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        val rawText = attr.rawString ?: attr.rawValue?.toString().orEmpty()
                        val summaryText =
                            if (attr.value == null && attr.worst == null && attr.threshold == null) {
                                ""
                            } else {
                                val valueText = attr.value?.let { "Value $it" } ?: ""
                                val worstText = attr.worst?.let { "Worst $it" } ?: ""
                                val thresholdText = attr.threshold?.let { "Th $it" } ?: ""
                                listOf(valueText, worstText, thresholdText)
                                    .filter { it.isNotEmpty() }
                                    .joinToString(" • ")
                            }

                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.Top,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Column(
                                modifier = Modifier.weight(0.55f),
                                verticalArrangement = Arrangement.spacedBy(2.dp),
                            ) {
                                Text(
                                    text = (attr.id?.let { "$it " } ?: "") + attr.name,
                                    style = MaterialTheme.typography.labelSmall,
                                    color = MaterialTheme.colorScheme.onSurface,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                if (summaryText.isNotEmpty() && rawText.isNotEmpty()) {
                                    Text(
                                        text = rawText,
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                }
                            }

                            Column(
                                modifier = Modifier.weight(0.45f),
                                horizontalAlignment = Alignment.End,
                                verticalArrangement = Arrangement.spacedBy(2.dp),
                            ) {
                                val rightText = if (summaryText.isNotEmpty()) summaryText else rawText
                                if (rightText.isNotEmpty()) {
                                    Text(
                                        text = rightText,
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 2,
                                        overflow = TextOverflow.Ellipsis,
                                        textAlign = TextAlign.End,
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ResourceMetricDetailsSheet(
    title: String,
    data: List<Double>,
    accent: Color,
    unitFormatter: (Double) -> String,
    onDismiss: () -> Unit,
) {
    BottomSheetScaffold(onDismiss = onDismiss) {
        Text(text = title, style = MaterialTheme.typography.titleLarge)
        MetricHistoryBlock(
            data = data,
            accent = accent,
            unitFormatter = unitFormatter,
            valueLabel = title,
        )
    }
}

@Composable
private fun DetailSectionTitle(title: String) {
    Text(
        text = title,
        style = MaterialTheme.typography.titleSmall,
    )
}

@Composable
private fun DetailStatRow(
    label: String,
    value: String,
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Text(
            text = value,
            style = MaterialTheme.typography.labelLarge,
        )
    }
}

@Composable
private fun MetricProgressRow(
    label: String,
    value: Double,
    accent: Color,
) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = label,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Text(
                text = ResourceFormatters.formatPercent(value),
                style = MaterialTheme.typography.titleSmall,
            )
        }
        Meter((value / 100.0).toFloat(), accent, height = 6.dp)
    }
}

@Composable
private fun NetworkInterfaceRow(
    name: String,
    snapshot: BeszelNetworkInterface,
) {
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
    ) {
        Column(
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                text = name,
                style = MaterialTheme.typography.titleSmall,
            )
            DetailStatRow(
                label = stringResource(R.string.beszel_download),
                value = formatNetRateBytesPerSec(snapshot.downloadRateBytesPerSec),
            )
            DetailStatRow(
                label = stringResource(R.string.beszel_upload),
                value = formatNetRateBytesPerSec(snapshot.uploadRateBytesPerSec),
            )
            snapshot.downloadTotalBytes?.let {
                DetailStatRow(
                    label = stringResource(R.string.beszel_total_download),
                    value = formatBytes(it),
                )
            }
            snapshot.uploadTotalBytes?.let {
                DetailStatRow(
                    label = stringResource(R.string.beszel_total_upload),
                    value = formatBytes(it),
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun DualMetricDetailsSheet(
    title: String,
    data: List<Double>,
    secondaryData: List<Double>,
    accent: Color,
    secondaryColor: Color,
    unitFormatter: (Double) -> String,
    primaryLegend: String,
    secondaryLegend: String,
    onDismiss: () -> Unit,
) {
    BottomSheetScaffold(onDismiss = onDismiss) {
        Text(text = title, style = MaterialTheme.typography.titleLarge)
        MetricHistoryBlock(
            data = data,
            accent = accent,
            unitFormatter = unitFormatter,
            valueLabel = title,
            secondaryData = secondaryData,
            secondaryColor = secondaryColor,
            primaryLegend = primaryLegend,
            secondaryLegend = secondaryLegend,
        )
    }
}
