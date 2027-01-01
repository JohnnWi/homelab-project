package com.homelab.app.ui.dockhand

import android.content.ClipData
import android.content.Context
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Dns
import androidx.compose.material.icons.filled.ErrorOutline
import androidx.compose.material.icons.filled.Layers
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Stop
import androidx.compose.material.icons.filled.Widgets
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.repository.DockhandContainer
import com.homelab.app.data.repository.DockhandContainerAction
import com.homelab.app.data.repository.DockhandContainerDetail
import com.homelab.app.data.repository.DockhandContainerFilter
import com.homelab.app.data.repository.DockhandDashboardData
import com.homelab.app.data.repository.DockhandEnvironment
import com.homelab.app.data.repository.DockhandSections
import com.homelab.app.data.repository.DockhandStack
import com.homelab.app.data.repository.DockhandStackAction
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.ActionTile
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.IconTile
import com.homelab.app.ui.components.KeyValueRow
import com.homelab.app.ui.components.MetricGrid
import com.homelab.app.ui.components.MetricTile
import com.homelab.app.ui.components.Notice
import com.homelab.app.ui.components.PanelNote
import com.homelab.app.ui.components.PanelRows
import com.homelab.app.ui.components.SectionHeader
import com.homelab.app.ui.components.ServiceIcon
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.StatusMark
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.components.TileCard
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.StatusRed
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.servicePageBrush
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

private fun dockhandPageBackground(
    isDarkTheme: Boolean,
    accent: Color,
): Brush = servicePageBrush(isDarkTheme, accent)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DockhandDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: DockhandViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val selectedEnvironmentId by viewModel.selectedEnvironmentId.collectAsStateWithLifecycle()
    val selectedFilter by viewModel.containerFilter.collectAsStateWithLifecycle()
    val filteredContainers by viewModel.filteredContainers.collectAsStateWithLifecycle()
    val selectedContainerId by viewModel.selectedContainerId.collectAsStateWithLifecycle()
    val containerDetailState by viewModel.containerDetailState.collectAsStateWithLifecycle()
    val selectedStack by viewModel.selectedStack.collectAsStateWithLifecycle()
    val stackDetailState by viewModel.stackDetailState.collectAsStateWithLifecycle()
    val selectedScheduleId by viewModel.selectedScheduleId.collectAsStateWithLifecycle()
    val selectedSchedule by viewModel.selectedSchedule.collectAsStateWithLifecycle()
    val scheduleDetailState by viewModel.scheduleDetailState.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val isRunningAction by viewModel.isRunningAction.collectAsStateWithLifecycle()
    val isSavingCompose by viewModel.isSavingCompose.collectAsStateWithLifecycle()
    val settings by viewModel.settingsUiState.collectAsStateWithLifecycle()

    var selectedTab by rememberSaveable { mutableStateOf(DockhandDashboardTab.OVERVIEW) }
    var showSettings by rememberSaveable { mutableStateOf(false) }

    val snackbarHostState = remember { SnackbarHostState() }

    LaunchedEffect(Unit) {
        viewModel.messages.collectLatest { message ->
            snackbarHostState.showSnackbar(message)
        }
    }

    val accent = ServiceType.DOCKHAND.primaryColor
    val isDarkTheme = MaterialTheme.colorScheme.background.luminance() < 0.45f
    val pageBrush = remember(isDarkTheme) { dockhandPageBackground(isDarkTheme, accent) }
    val lifecycleOwner = LocalLifecycleOwner.current

    DisposableEffect(lifecycleOwner) {
        val observer =
            LifecycleEventObserver { _, event ->
                when (event) {
                    Lifecycle.Event.ON_START -> viewModel.setScreenActive(true)
                    Lifecycle.Event.ON_STOP -> viewModel.setScreenActive(false)
                    else -> Unit
                }
            }
        lifecycleOwner.lifecycle.addObserver(observer)
        viewModel.setScreenActive(
            lifecycleOwner.lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED),
        )
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            viewModel.setScreenActive(false)
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_dockhand),
                        style = MaterialTheme.typography.headlineSmall,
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
                    IconButton(onClick = { viewModel.fetchDashboard(forceLoading = false) }, enabled = !isRefreshing) {
                        Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                    }
                    IconButton(onClick = { showSettings = true }) {
                        Icon(Icons.Default.Settings, contentDescription = stringResource(R.string.dockhand_settings_title))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
        snackbarHost = { SnackbarHost(snackbarHostState) },
        containerColor = MaterialTheme.colorScheme.background,
    ) { paddingValues ->
        Box(
            modifier =
                Modifier
                    .fillMaxSize()
                    .background(pageBrush),
        ) {
            when (val state = uiState) {
                UiState.Loading, UiState.Idle -> {
                    LoadingScreen(Modifier.padding(paddingValues))
                }

                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = { state.retryAction?.invoke() ?: viewModel.fetchDashboard(forceLoading = true) },
                        modifier = Modifier.padding(paddingValues),
                    )
                }

                UiState.Offline -> {
                    ErrorScreen(
                        message = "",
                        onRetry = { viewModel.fetchDashboard(forceLoading = true) },
                        isOffline = true,
                        modifier = Modifier.padding(paddingValues),
                    )
                }

                is UiState.Success -> {
                    DockhandDashboardContent(
                        data = state.data,
                        accent = accent,
                        instances = instances,
                        selectedInstanceId = viewModel.instanceId,
                        selectedEnvironmentId = selectedEnvironmentId,
                        selectedFilter = selectedFilter,
                        selectedTab = selectedTab,
                        settings = settings,
                        filteredContainers = filteredContainers,
                        onSelectInstance = { instanceId ->
                            viewModel.setPreferredInstance(instanceId)
                            onNavigateToInstance(instanceId)
                        },
                        onSelectEnvironment = viewModel::selectEnvironment,
                        onSelectFilter = viewModel::selectFilter,
                        onSelectTab = { selectedTab = it },
                        onOpenContainer = viewModel::openContainerDetail,
                        onOpenStack = viewModel::openStackDetail,
                        onOpenSchedule = viewModel::openScheduleDetail,
                        modifier =
                            Modifier
                                .fillMaxSize()
                                .padding(paddingValues),
                    )
                }
            }

            if (selectedContainerId != null) {
                ModalBottomSheet(onDismissRequest = viewModel::closeContainerDetail) {
                    DockhandContainerDetailSheet(
                        state = containerDetailState,
                        isRunningAction = isRunningAction,
                        onRefresh = { viewModel.refreshContainerDetail(forceLoading = false) },
                        onAction = viewModel::runContainerAction,
                    )
                }
            }

            if (selectedStack != null) {
                ModalBottomSheet(onDismissRequest = viewModel::closeStackDetail) {
                    DockhandStackDetailSheet(
                        stack = selectedStack,
                        detailState = stackDetailState,
                        relatedContainers = (uiState as? UiState.Success)?.data?.containers.orEmpty(),
                        isRunningAction = isRunningAction,
                        isSavingCompose = isSavingCompose,
                        onRefresh = { viewModel.refreshStackDetail(forceLoading = false) },
                        onAction = viewModel::runStackAction,
                        onOpenContainer = { containerId ->
                            viewModel.closeStackDetail()
                            viewModel.openContainerDetail(containerId)
                        },
                        onSaveCompose = viewModel::saveStackCompose,
                    )
                }
            }

            if (selectedScheduleId != null) {
                ModalBottomSheet(onDismissRequest = viewModel::closeScheduleDetail) {
                    DockhandScheduleDetailSheet(
                        schedule = selectedSchedule,
                        detailState = scheduleDetailState,
                        activityItems = (uiState as? UiState.Success)?.data?.activity.orEmpty(),
                        onRefresh = { viewModel.refreshScheduleDetail(forceLoading = false) },
                    )
                }
            }

            if (showSettings) {
                ModalBottomSheet(onDismissRequest = { showSettings = false }) {
                    DockhandSettingsSheet(
                        settings = settings,
                        onUpdateSettings = viewModel::updateSettings,
                    )
                }
            }
        }
    }
}

@Composable
private fun dockhandSectionNames(sections: List<String>): String {
    val names = mutableListOf<String>()
    for (section in sections) {
        names +=
            stringResource(
                when (section) {
                    DockhandSections.ENVIRONMENTS -> R.string.dockhand_environments
                    DockhandSections.CONTAINERS -> R.string.dockhand_containers
                    DockhandSections.STACKS -> R.string.dockhand_stacks
                    DockhandSections.IMAGES -> R.string.dockhand_images
                    DockhandSections.VOLUMES -> R.string.dockhand_volumes
                    DockhandSections.NETWORKS -> R.string.dockhand_networks
                    DockhandSections.ACTIVITY -> R.string.dockhand_activity
                    DockhandSections.SCHEDULES -> R.string.dockhand_schedules
                    else -> R.string.dockhand_containers
                },
            )
    }
    return names.joinToString(", ")
}

@Composable
private fun DockhandDashboardContent(
    data: DockhandDashboardData,
    accent: Color,
    instances: List<com.homelab.app.domain.model.ServiceInstance>,
    selectedInstanceId: String,
    selectedEnvironmentId: String?,
    selectedFilter: DockhandContainerFilter,
    selectedTab: DockhandDashboardTab,
    settings: DockhandViewModel.DockhandSettingsUiState,
    filteredContainers: List<DockhandContainer>,
    onSelectInstance: (String) -> Unit,
    onSelectEnvironment: (String?) -> Unit,
    onSelectFilter: (DockhandContainerFilter) -> Unit,
    onSelectTab: (DockhandDashboardTab) -> Unit,
    onOpenContainer: (String) -> Unit,
    onOpenStack: (String) -> Unit,
    onOpenSchedule: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    LazyColumn(
        modifier = modifier,
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (data.partialErrors.isNotEmpty()) {
            item {
                Notice(
                    StatusTone.Warning,
                    stringResource(R.string.dockhand_partial_error, dockhandSectionNames(data.partialErrors)),
                )
            }
        }

        if (instances.isNotEmpty()) {
            item {
                ServiceInstancePicker(
                    instances = instances,
                    selectedInstanceId = selectedInstanceId,
                    onInstanceSelected = { onSelectInstance(it.id) },
                    label = stringResource(R.string.dockhand_instance_label),
                )
            }
        }

        item {
            DockhandEnvironmentRow(
                environments = data.environments,
                selectedEnvironmentId = selectedEnvironmentId,
                onSelectEnvironment = onSelectEnvironment,
            )
        }

        item {
            DockhandOverviewSection(
                data = data,
                accent = accent,
                selectedFilter = selectedFilter,
                onSelectFilter = {
                    onSelectFilter(it)
                    onSelectTab(DockhandDashboardTab.CONTAINERS)
                },
            )
        }

        item {
            DockhandTabSelector(
                selectedTab = selectedTab,
                filteredContainersCount = filteredContainers.size,
                stacksCount = data.stacks.size,
                activityCount = data.activity.size,
                schedulesCount = data.schedules.size,
                onSelectTab = onSelectTab,
            )
        }

        when (selectedTab) {
            DockhandDashboardTab.OVERVIEW -> {
                item {
                    DockhandResourcesCard(
                        data = data,
                    )
                }

                item {
                    SectionTitle(title = stringResource(R.string.dockhand_containers), trailing = filteredContainers.size.toString())
                }

                val previewContainers = filteredContainers.take(3)
                if (previewContainers.isEmpty()) {
                    item { PlaceholderCard(text = stringResource(R.string.dockhand_no_containers)) }
                } else {
                    items(previewContainers, key = { it.id }) { container ->
                        DockhandContainerCard(
                            container = container,
                            onClick = { onOpenContainer(container.id) },
                        )
                    }
                }

                item {
                    SectionTitle(title = stringResource(R.string.dockhand_stacks), trailing = data.stacks.size.toString())
                }

                val previewStacks = data.stacks.take(3)
                if (previewStacks.isEmpty()) {
                    item { PlaceholderCard(text = stringResource(R.string.dockhand_no_stacks)) }
                } else {
                    items(previewStacks, key = { it.id }) { stack ->
                        DockhandStackCard(
                            stack = stack,
                            onClick = { onOpenStack(stack.name) },
                        )
                    }
                }
            }

            DockhandDashboardTab.CONTAINERS -> {
                item {
                    SectionTitle(title = stringResource(R.string.dockhand_containers), trailing = filteredContainers.size.toString())
                }

                if (filteredContainers.isEmpty()) {
                    item { PlaceholderCard(text = stringResource(R.string.dockhand_no_containers)) }
                } else {
                    items(filteredContainers, key = { it.id }) { container ->
                        DockhandContainerCard(
                            container = container,
                            onClick = { onOpenContainer(container.id) },
                        )
                    }
                }
            }

            DockhandDashboardTab.STACKS -> {
                item {
                    SectionTitle(title = stringResource(R.string.dockhand_stacks), trailing = data.stacks.size.toString())
                }

                if (data.stacks.isEmpty()) {
                    item { PlaceholderCard(text = stringResource(R.string.dockhand_no_stacks)) }
                } else {
                    items(data.stacks, key = { it.id }) { stack ->
                        DockhandStackCard(
                            stack = stack,
                            onClick = { onOpenStack(stack.name) },
                        )
                    }
                }
            }

            DockhandDashboardTab.ACTIVITY -> {
                val activityItems = data.activity.take(settings.activityLimit.coerceIn(5, 100))
                item {
                    SectionTitle(title = stringResource(R.string.dockhand_activity), trailing = data.activity.size.toString())
                }
                if (activityItems.isEmpty()) {
                    item { PlaceholderCard(text = stringResource(R.string.no_data)) }
                } else {
                    items(activityItems, key = { it.id }) { item ->
                        DockhandActivityCard(
                            item = item,
                            showRaw = settings.showRawActivity,
                        )
                    }
                }
            }

            DockhandDashboardTab.SCHEDULES -> {
                val schedules = data.schedules.take(20)
                item {
                    SectionTitle(title = stringResource(R.string.dockhand_schedules), trailing = data.schedules.size.toString())
                }
                if (schedules.isEmpty()) {
                    item { PlaceholderCard(text = stringResource(R.string.no_data)) }
                } else {
                    items(schedules, key = { it.id }) { item ->
                        DockhandScheduleCard(
                            item = item,
                            onClick = { onOpenSchedule(item.id) },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun DockhandOverviewSection(
    data: DockhandDashboardData,
    accent: Color,
    selectedFilter: DockhandContainerFilter,
    onSelectFilter: (DockhandContainerFilter) -> Unit,
) {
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
                ServiceIcon(
                    type = ServiceType.DOCKHAND,
                    size = 46.dp,
                    iconSize = 28.dp,
                    cornerRadius = 12.dp,
                )
                Spacer(modifier = Modifier.width(10.dp))
                Text(
                    text = stringResource(R.string.home_summary_title),
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.weight(1f),
                )
            }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                DockhandStatCard(
                    modifier = Modifier.weight(1f),
                    title = stringResource(R.string.dockhand_summary_total),
                    value = data.stats.totalContainers.toString(),
                    icon = Icons.Default.Widgets,
                    selected = selectedFilter == DockhandContainerFilter.ALL,
                    tint = accent,
                    onClick = { onSelectFilter(DockhandContainerFilter.ALL) },
                )
                DockhandStatCard(
                    modifier = Modifier.weight(1f),
                    title = stringResource(R.string.dockhand_summary_running),
                    value = data.stats.runningContainers.toString(),
                    icon = Icons.Default.PlayArrow,
                    selected = selectedFilter == DockhandContainerFilter.RUNNING,
                    tint = StatusGreen,
                    onClick = { onSelectFilter(DockhandContainerFilter.RUNNING) },
                )
            }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                DockhandStatCard(
                    modifier = Modifier.weight(1f),
                    title = stringResource(R.string.dockhand_summary_stopped),
                    value = data.stats.stoppedContainers.toString(),
                    icon = Icons.Default.Stop,
                    selected = selectedFilter == DockhandContainerFilter.STOPPED,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    onClick = { onSelectFilter(DockhandContainerFilter.STOPPED) },
                )
                DockhandStatCard(
                    modifier = Modifier.weight(1f),
                    title = stringResource(R.string.dockhand_summary_issues),
                    value = data.stats.issueContainers.toString(),
                    icon = Icons.Default.ErrorOutline,
                    selected = selectedFilter == DockhandContainerFilter.ISSUES,
                    tint = MaterialTheme.colorScheme.error,
                    onClick = { onSelectFilter(DockhandContainerFilter.ISSUES) },
                )
            }
        }
    }
}

@Composable
private fun DockhandStatCard(
    modifier: Modifier = Modifier,
    title: String,
    value: String,
    icon: ImageVector,
    selected: Boolean,
    tint: Color,
    onClick: () -> Unit,
) {
    MetricTile(label = title, value = value, modifier = modifier, icon = icon, tint = tint, selected = selected, onClick = onClick)
}

@Composable
private fun DockhandTabSelector(
    selectedTab: DockhandDashboardTab,
    filteredContainersCount: Int,
    stacksCount: Int,
    activityCount: Int,
    schedulesCount: Int,
    onSelectTab: (DockhandDashboardTab) -> Unit,
) {
    LazyRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s)) {
        items(DockhandDashboardTab.entries) { tab ->
            val count =
                when (tab) {
                    DockhandDashboardTab.OVERVIEW -> null
                    DockhandDashboardTab.CONTAINERS -> filteredContainersCount
                    DockhandDashboardTab.STACKS -> stacksCount
                    DockhandDashboardTab.ACTIVITY -> activityCount
                    DockhandDashboardTab.SCHEDULES -> schedulesCount
                }
            FilterChip(
                selected = tab == selectedTab,
                onClick = { onSelectTab(tab) },
                label = { Text(stringResource(tab.labelRes()) + if (count != null) " · $count" else "") },
                leadingIcon = { Icon(tab.icon(), contentDescription = null, modifier = Modifier.size(16.dp)) },
            )
        }
    }
}

private enum class DockhandDashboardTab {
    OVERVIEW,
    CONTAINERS,
    STACKS,
    ACTIVITY,
    SCHEDULES,
    ;

    fun labelRes(): Int =
        when (this) {
            OVERVIEW -> R.string.home_summary_title
            CONTAINERS -> R.string.dockhand_containers
            STACKS -> R.string.dockhand_stacks
            ACTIVITY -> R.string.dockhand_activity
            SCHEDULES -> R.string.dockhand_schedules
        }

    fun icon(): ImageVector =
        when (this) {
            OVERVIEW -> Icons.Default.Widgets
            CONTAINERS -> Icons.Default.PlayArrow
            STACKS -> Icons.Default.Layers
            ACTIVITY -> Icons.Default.ErrorOutline
            SCHEDULES -> Icons.Default.Refresh
        }
}

@Composable
private fun DockhandEnvironmentRow(
    environments: List<DockhandEnvironment>,
    selectedEnvironmentId: String?,
    onSelectEnvironment: (String?) -> Unit,
) {
    if (environments.isEmpty()) return

    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
    ) {
        Column(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(Spacing.l),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                text = stringResource(R.string.dockhand_environments),
                style = MaterialTheme.typography.labelLarge,
            )

            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FilterChip(
                    selected = selectedEnvironmentId == null,
                    onClick = { onSelectEnvironment(null) },
                    label = { Text(text = stringResource(R.string.all), maxLines = 1) },
                )

                environments.take(4).forEach { env ->
                    FilterChip(
                        selected = selectedEnvironmentId == env.id,
                        onClick = { onSelectEnvironment(env.id) },
                        label = { Text(text = env.name, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                        leadingIcon =
                            if (env.isDefault) {
                                { Icon(Icons.Default.CheckCircle, contentDescription = null, modifier = Modifier.size(16.dp)) }
                            } else {
                                null
                            },
                    )
                }
            }
        }
    }
}

private fun containerTone(container: DockhandContainer): StatusTone =
    when {
        container.isIssue -> StatusTone.Error
        container.isRunning -> StatusTone.Ok
        else -> StatusTone.Unknown
    }

@Composable
private fun DockhandContainerCard(
    container: DockhandContainer,
    onClick: () -> Unit,
) {
    val healthTone =
        when {
            container.health.isNullOrBlank() -> null
            container.health.contains("unhealthy", true) || container.health.contains("fail", true) -> StatusTone.Error
            container.health.contains("start", true) -> StatusTone.Warning
            container.health.contains("healthy", true) -> StatusTone.Ok
            else -> StatusTone.Unknown
        }

    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier =
            Modifier
                .fillMaxWidth()
                .clickable(onClick = onClick),
    ) {
        Column(
            modifier = Modifier.padding(Spacing.l),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = container.name,
                    style = MaterialTheme.typography.titleSmall,
                    modifier = Modifier.weight(1f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Icon(
                    imageVector = Icons.AutoMirrored.Filled.KeyboardArrowRight,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            Text(
                text = container.image,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                StatusMark(containerTone(container), container.state)
                if (!container.health.isNullOrBlank() && healthTone != null) {
                    StatusMark(healthTone, container.health)
                }
                Spacer(modifier = Modifier.weight(1f))
                Text(
                    text = container.portsSummary,
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Composable
private fun DockhandStackCard(
    stack: DockhandStack,
    onClick: () -> Unit,
) {
    val running = stack.status.lowercase().contains("running") || stack.status.lowercase().contains("up")

    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier =
            Modifier
                .fillMaxWidth()
                .clickable(onClick = onClick),
    ) {
        Row(
            modifier = Modifier.padding(Spacing.l),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            IconTile(Icons.Default.Layers, tint = ServiceType.DOCKHAND.primaryColor)

            Column(modifier = Modifier.weight(1f)) {
                Text(text = stack.name, style = MaterialTheme.typography.titleSmall, maxLines = 1)
                Text(
                    text = stack.source?.takeIf { it.isNotBlank() } ?: stack.status,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }

            StatusMark(if (running) StatusTone.Ok else StatusTone.Unknown, stack.status)
            Text(
                text = stack.services.toString(),
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.onSurface,
            )
            Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun DockhandResourcesCard(data: DockhandDashboardData) {
    HomelabPanel(title = stringResource(R.string.dockhand_resources)) {
        MetricGrid(
            metrics =
                listOf(
                    stringResource(R.string.dockhand_images) to data.stats.images.toString(),
                    stringResource(R.string.dockhand_volumes) to data.stats.volumes.toString(),
                    stringResource(R.string.dockhand_networks) to data.stats.networks.toString(),
                    stringResource(R.string.dockhand_stacks) to data.stats.stacks.toString(),
                ),
            columns = 2,
        )
    }
}

@Composable
private fun DockhandActivityCard(
    item: com.homelab.app.data.repository.DockhandActivityItem,
    showRaw: Boolean,
) {
    val tone =
        when {
            item.status.contains("fail", true) || item.status.contains("error", true) || item.status.contains("die", true) ||
                item.status.contains("kill", true) -> StatusTone.Error
            item.status.contains("pending", true) -> StatusTone.Warning
            item.status.contains("stop", true) || item.status.contains("created", true) -> StatusTone.Unknown
            else -> StatusTone.Ok
        }
    val categoryLabel =
        when {
            "${item.action} ${item.target}".contains("schedule", true) ||
                "${item.action} ${item.target}".contains("cron", true) ||
                "${item.action} ${item.target}".contains("cleanup", true) -> stringResource(R.string.dockhand_schedules)
            "${item.action} ${item.target}".contains("stack", true) ||
                "${item.action} ${item.target}".contains("compose", true) -> stringResource(R.string.dockhand_stacks)
            else -> stringResource(R.string.dockhand_containers)
        }
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
    ) {
        Column(modifier = Modifier.padding(Spacing.l), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                IconTile(
                    when {
                        item.status.contains("fail", true) || item.status.contains("error", true) -> Icons.Default.ErrorOutline
                        item.action.contains("start", true) -> Icons.Default.PlayArrow
                        else -> Icons.Default.CheckCircle
                    },
                    tint = tone.color,
                )

                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(
                        text = activityTitle(item, showRaw),
                        style = MaterialTheme.typography.titleSmall,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = activitySubtitle(item, showRaw),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }

                StatusMark(tone, formatActivityText(item.status, showRaw))
            }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Tag(categoryLabel)
                formatDockhandDate(item.createdAt)?.let { timestamp ->
                    Text(
                        text = timestamp,
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }
    }
}

@Composable
private fun DockhandScheduleCard(
    item: com.homelab.app.data.repository.DockhandScheduleItem,
    onClick: () -> Unit,
) {
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier =
            Modifier
                .fillMaxWidth()
                .clickable(onClick = onClick),
    ) {
        Column(modifier = Modifier.padding(Spacing.l), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(text = item.name, style = MaterialTheme.typography.titleSmall, modifier = Modifier.weight(1f))
                StatusMark(
                    if (item.enabled) StatusTone.Ok else StatusTone.Unknown,
                    if (item.enabled) stringResource(R.string.home_status_online) else stringResource(R.string.dockhand_schedule_disabled),
                )
                Spacer(modifier = Modifier.width(6.dp))
                Icon(
                    Icons.AutoMirrored.Filled.KeyboardArrowRight,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            if (!item.schedule.isNullOrBlank()) {
                Text(text = item.schedule, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            if (!item.nextRun.isNullOrBlank()) {
                Text(
                    text =
                        stringResource(
                            R.string.dockhand_label_next_at,
                            formatDockhandDate(item.nextRun) ?: item.nextRun,
                        ),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun DockhandSettingsSheet(
    settings: DockhandViewModel.DockhandSettingsUiState,
    onUpdateSettings: (update: (DockhandViewModel.DockhandSettingsUiState) -> DockhandViewModel.DockhandSettingsUiState) -> Unit,
) {
    Column(
        modifier =
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(
            text = stringResource(R.string.dockhand_settings_title),
            style = MaterialTheme.typography.titleLarge,
        )

        Surface(
            shape = PanelShape,
            color = MaterialTheme.colorScheme.surfaceContainerLow,
            border = panelBorder(),
        ) {
            Column(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .padding(Spacing.l),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(
                    stringResource(R.string.dockhand_settings_refresh_section),
                    style = MaterialTheme.typography.labelLarge,
                )
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        stringResource(R.string.dockhand_settings_auto_refresh),
                        style = MaterialTheme.typography.bodyMedium,
                        modifier = Modifier.weight(1f),
                    )
                    Switch(
                        checked = settings.autoRefreshEnabled,
                        onCheckedChange = { value ->
                            onUpdateSettings { current ->
                                current.copy(autoRefreshEnabled = value)
                            }
                        },
                    )
                }

                Text(
                    text = stringResource(R.string.dockhand_settings_refresh_interval),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    listOf(15, 30, 45, 60, 120).forEach { seconds ->
                        FilterChip(
                            selected = settings.refreshIntervalSeconds == seconds,
                            onClick = {
                                onUpdateSettings { current ->
                                    current.copy(refreshIntervalSeconds = seconds)
                                }
                            },
                            enabled = settings.autoRefreshEnabled,
                            label = { Text("${seconds}s", maxLines = 1) },
                        )
                    }
                }
            }
        }

        Surface(
            shape = PanelShape,
            color = MaterialTheme.colorScheme.surfaceContainerLow,
            border = panelBorder(),
        ) {
            Column(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .padding(Spacing.l),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(
                    stringResource(R.string.dockhand_settings_data_section),
                    style = MaterialTheme.typography.labelLarge,
                )

                Text(
                    text = stringResource(R.string.dockhand_settings_activity_limit),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    listOf(10, 20, 50, 100).forEach { limit ->
                        FilterChip(
                            selected = settings.activityLimit == limit,
                            onClick = {
                                onUpdateSettings { current ->
                                    current.copy(activityLimit = limit)
                                }
                            },
                            label = { Text(limit.toString()) },
                        )
                    }
                }

                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        stringResource(R.string.dockhand_settings_show_raw_activity),
                        style = MaterialTheme.typography.bodyMedium,
                        modifier = Modifier.weight(1f),
                    )
                    Switch(
                        checked = settings.showRawActivity,
                        onCheckedChange = { value ->
                            onUpdateSettings { current ->
                                current.copy(showRawActivity = value)
                            }
                        },
                    )
                }
            }
        }
    }
}

private fun formatActivityText(
    raw: String,
    showRaw: Boolean,
): String {
    if (showRaw) return raw
    val cleaned =
        raw
            .replace('_', ' ')
            .replace(':', ' ')
            .replace('-', ' ')
            .trim()
    if (cleaned.isBlank()) return raw
    return cleaned
        .split(Regex("\\s+"))
        .joinToString(" ") { token ->
            token.lowercase().replaceFirstChar { it.uppercase() }
        }
}

private fun dockhandDetailMap(details: List<Pair<String, String>>): Map<String, String> =
    buildMap {
        details.forEach { (key, value) ->
            putIfAbsent(key.lowercase(), value)
        }
    }

private fun compactDockhandValue(
    raw: String,
    limit: Int = 180,
): String {
    val normalized =
        raw
            .replace('\n', ' ')
            .trim()
    return if (normalized.length <= limit) normalized else normalized.take(limit) + "..."
}

private fun compactDockhandHeadlineValue(
    raw: String,
    limit: Int = 44,
): String {
    val normalized = raw.trim()
    if (normalized.isBlank()) return "-"
    if (normalized.length <= limit) return normalized
    return normalized.take(limit - 1) + "…"
}

private fun dockhandLabel(
    context: Context,
    key: String,
): String =
    when (key.lowercase()) {
        "state" -> context.getString(R.string.dockhand_state)
        "status" -> context.getString(R.string.dockhand_status)
        "ports" -> context.getString(R.string.dockhand_ports)
        "health" -> context.getString(R.string.dockhand_health)
        "created", "createdat" -> context.getString(R.string.dockhand_label_created)
        "platform" -> context.getString(R.string.dockhand_label_platform)
        "runtime" -> context.getString(R.string.dockhand_label_runtime)
        "driver" -> context.getString(R.string.dockhand_label_driver)
        "restartpolicy" -> context.getString(R.string.dockhand_label_restart_policy)
        "networkmode" -> context.getString(R.string.dockhand_label_network_mode)
        "command" -> context.getString(R.string.dockhand_label_command)
        "entrypoint" -> context.getString(R.string.dockhand_label_entrypoint)
        "services" -> context.getString(R.string.dockhand_label_services)
        "source" -> context.getString(R.string.dockhand_label_source)
        "sourcetype" -> context.getString(R.string.dockhand_label_source_type)
        "environment", "environmentid" -> context.getString(R.string.dockhand_label_environment)
        "schedule", "cronexpression" -> context.getString(R.string.dockhand_label_schedule)
        "nextrun" -> context.getString(R.string.dockhand_label_next_run)
        "lastrun", "lastexecution" -> context.getString(R.string.dockhand_label_last_run)
        "description" -> context.getString(R.string.dockhand_label_description)
        "entityname" -> context.getString(R.string.dockhand_label_entity)
        "issystem" -> context.getString(R.string.dockhand_label_system)
        "enabled" -> context.getString(R.string.dockhand_label_enabled)
        "recentexecutions" -> context.getString(R.string.dockhand_label_recent_runs)
        "id" -> context.getString(R.string.dockhand_label_id)
        else -> formatActivityText(key, showRaw = false)
    }

private fun formatDockhandDate(raw: String?): String? {
    val value = raw?.trim().orEmpty()
    if (value.isBlank()) return null
    if (value.startsWith("{") || value.startsWith("[")) return null
    return runCatching {
        DateTimeFormatter
            .ofPattern("dd MMM yyyy, HH:mm")
            .withZone(ZoneId.systemDefault())
            .format(Instant.parse(value))
    }.getOrElse {
        if (value.contains('T')) value else null
    }
}

private fun dockhandBoolLabel(
    raw: String?,
    onlineLabel: String,
    disabledLabel: String,
): String? =
    when (raw?.trim()?.lowercase()) {
        "1", "true", "yes" -> onlineLabel
        "0", "false", "no" -> disabledLabel
        else -> null
    }

private fun dockhandExecutionSummary(raw: String?): String? {
    val value = raw?.trim().orEmpty()
    if (value.isBlank()) return null
    val completedCount = "completedAt".toRegex().findAll(value).count()
    return if (completedCount > 0) completedCount.toString() else compactDockhandValue(value, limit = 80)
}

private fun activityTitle(
    item: com.homelab.app.data.repository.DockhandActivityItem,
    showRaw: Boolean,
): String {
    val target = formatActivityText(item.target, showRaw)
    return if (target.isNotBlank() && target != "-") target else formatActivityText(item.action, showRaw)
}

private fun activitySubtitle(
    item: com.homelab.app.data.repository.DockhandActivityItem,
    showRaw: Boolean,
): String {
    val action = formatActivityText(item.action, showRaw)
    val status = formatActivityText(item.status, showRaw)
    return if (action.equals(status, ignoreCase = true)) action else "$action • $status"
}

@Composable
private fun DockhandContainerDetailSheet(
    state: UiState<DockhandContainerDetail>,
    isRunningAction: Boolean,
    onRefresh: () -> Unit,
    onAction: (DockhandContainerAction) -> Unit,
) {
    val clipboard = LocalClipboard.current
    val context = LocalContext.current
    val clipboardScope = rememberCoroutineScope()
    var showFullLogs by remember(state) { mutableStateOf(false) }
    var showAdvancedDetails by remember(state) { mutableStateOf(false) }
    val contentScroll = rememberScrollState()
    when (state) {
        UiState.Loading, UiState.Idle -> {
            Box(modifier = Modifier.fillMaxWidth().heightIn(min = 260.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator()
            }
        }
        is UiState.Error -> {
            Column(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(text = state.message, style = MaterialTheme.typography.bodyMedium)
                Button(onClick = { state.retryAction?.invoke() ?: onRefresh() }, shape = FieldShape) {
                    Text(stringResource(R.string.retry))
                }
            }
        }
        UiState.Offline -> {
            Column(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(text = stringResource(R.string.error_server_unreachable))
                Button(onClick = onRefresh, shape = FieldShape) { Text(stringResource(R.string.retry)) }
            }
        }
        is UiState.Success -> {
            val detail = state.data
            val stateLabel = dockhandLabel(context, "state")
            val statusLabel = dockhandLabel(context, "status")
            val portsLabel = dockhandLabel(context, "ports")
            val healthLabel = dockhandLabel(context, "health")
            val detailMap = dockhandDetailMap(detail.rawDetails)
            val overviewRows =
                buildList {
                    add(stateLabel to detail.container.state)
                    add(statusLabel to detail.container.status)
                    add(portsLabel to detail.container.portsSummary)
                    detail.container.health?.takeIf { it.isNotBlank() }?.let {
                        add(healthLabel to it)
                    }
                    detailMap["created"]?.takeIf { it.isNotBlank() }?.let {
                        add(dockhandLabel(context, "created") to (formatDockhandDate(it) ?: compactDockhandValue(it)))
                    }
                    detailMap["platform"]?.takeIf { it.isNotBlank() }?.let {
                        add(
                            dockhandLabel(context, "platform") to compactDockhandValue(it),
                        )
                    }
                    detailMap["runtime"]?.takeIf { it.isNotBlank() }?.let {
                        add(dockhandLabel(context, "runtime") to compactDockhandValue(it))
                    }
                    detailMap["driver"]?.takeIf { it.isNotBlank() }?.let {
                        add(
                            dockhandLabel(context, "driver") to compactDockhandValue(it),
                        )
                    }
                    detailMap["restartpolicy"]?.takeIf { it.isNotBlank() }?.let {
                        add(dockhandLabel(context, "restartpolicy") to compactDockhandValue(it))
                    }
                    detailMap["networkmode"]?.takeIf { it.isNotBlank() }?.let {
                        add(dockhandLabel(context, "networkmode") to compactDockhandValue(it))
                    }
                    detailMap["command"]?.takeIf { it.isNotBlank() }?.let {
                        add(dockhandLabel(context, "command") to compactDockhandValue(it))
                    }
                    detailMap["entrypoint"]?.takeIf { it.isNotBlank() }?.let {
                        add(dockhandLabel(context, "entrypoint") to compactDockhandValue(it))
                    }
                }
            val primaryRows = overviewRows.take(6)
            val secondaryRows = overviewRows.drop(6)
            val logLines = detail.logs.lines()
            val displayLogs =
                if (showFullLogs || logLines.size <= 18) {
                    detail.logs
                } else {
                    logLines.take(18).joinToString("\n")
                }

            Column(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .heightIn(max = 740.dp)
                        .verticalScroll(contentScroll)
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(detail.container.name, style = MaterialTheme.typography.titleLarge)
                    Text(
                        compactDockhandHeadlineValue(detail.container.image),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }

                Spacer(modifier = Modifier.height(12.dp))
                DockhandActionButtons(
                    isBusy = isRunningAction,
                    onRefresh = onRefresh,
                    onStart = { onAction(DockhandContainerAction.START) },
                    onStop = { onAction(DockhandContainerAction.STOP) },
                    onRestart = { onAction(DockhandContainerAction.RESTART) },
                )

                Spacer(modifier = Modifier.height(12.dp))
                SectionTitle(title = stringResource(R.string.dockhand_details), trailing = overviewRows.size.toString())

                Spacer(modifier = Modifier.height(8.dp))
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    StatusBadge(containerTone(detail.container), detail.container.state)
                    Tag(detail.container.status)
                    if (!detail.container.health.isNullOrBlank()) {
                        Tag(detail.container.health)
                    }
                }

                Spacer(modifier = Modifier.height(8.dp))
                DockhandDetailGrid(rows = primaryRows)

                if (secondaryRows.isNotEmpty()) {
                    Spacer(modifier = Modifier.height(8.dp))
                    OutlinedButton(onClick = { showAdvancedDetails = !showAdvancedDetails }, shape = FieldShape) {
                        Text(
                            if (showAdvancedDetails) {
                                stringResource(R.string.dockhand_hide_extra_details)
                            } else {
                                stringResource(R.string.dockhand_show_more_details)
                            },
                        )
                    }
                }

                if (showAdvancedDetails && secondaryRows.isNotEmpty()) {
                    Spacer(modifier = Modifier.height(8.dp))
                    DockhandDetailGrid(rows = secondaryRows)
                }

                Spacer(modifier = Modifier.height(12.dp))
                SectionTitle(
                    title = stringResource(R.string.dockhand_logs),
                    trailing = if (detail.logs.isNotBlank()) logLines.size.toString() else null,
                )

                Spacer(modifier = Modifier.height(8.dp))
                DockhandLogViewer(
                    logs = detail.logs,
                    displayLogs = displayLogs,
                    lineCount = logLines.size,
                    onCopy = {
                        clipboardScope.launch {
                            clipboard.setClipEntry(
                                ClipEntry(
                                    ClipData.newPlainText(
                                        context.getString(R.string.copy),
                                        detail.logs,
                                    ),
                                ),
                            )
                        }
                        Toast.makeText(context, context.getString(R.string.copy), Toast.LENGTH_SHORT).show()
                    },
                )

                if (logLines.size > 18) {
                    Spacer(modifier = Modifier.height(8.dp))
                    OutlinedButton(onClick = { showFullLogs = !showFullLogs }, shape = FieldShape) {
                        Text(
                            if (showFullLogs) {
                                stringResource(R.string.dockhand_show_less_logs)
                            } else {
                                stringResource(R.string.dockhand_show_full_logs)
                            },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun DockhandStackDetailSheet(
    stack: DockhandStack?,
    detailState: UiState<com.homelab.app.data.repository.DockhandStackDetail>,
    relatedContainers: List<DockhandContainer>,
    isRunningAction: Boolean,
    isSavingCompose: Boolean,
    onRefresh: () -> Unit,
    onAction: (DockhandStackAction) -> Unit,
    onOpenContainer: (String) -> Unit,
    onSaveCompose: (String) -> Unit,
) {
    if (stack == null) return
    val clipboard = LocalClipboard.current
    val context = LocalContext.current
    val clipboardScope = rememberCoroutineScope()
    var isEditingCompose by rememberSaveable(stack.name) { mutableStateOf(false) }
    var composeDraft by remember(stack.name) { mutableStateOf("") }
    var showAdvancedDetails by rememberSaveable(stack.name) { mutableStateOf(false) }
    val contentScroll = rememberScrollState()
    val stackContainers =
        remember(stack.name, stack.environmentId, relatedContainers) {
            val stackNeedle = stack.name.lowercase()
            relatedContainers
                .filter { container ->
                    val envMatches =
                        stack.environmentId.isNullOrBlank() ||
                            container.environmentId.isNullOrBlank() ||
                            container.environmentId == stack.environmentId
                    val loweredName = container.name.lowercase()
                    envMatches && (loweredName.startsWith("${stackNeedle}_") || loweredName.contains(stackNeedle))
                }.sortedWith(compareByDescending<DockhandContainer> { it.isRunning }.thenBy { it.name.lowercase() })
                .take(8)
        }

    LaunchedEffect(detailState, isEditingCompose) {
        if (!isEditingCompose && detailState is UiState.Success) {
            composeDraft = detailState.data.compose
        }
    }

    Column(
        modifier =
            Modifier
                .fillMaxWidth()
                .heightIn(max = 760.dp)
                .verticalScroll(contentScroll)
                .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(text = stack.name, style = MaterialTheme.typography.titleLarge)
        Spacer(modifier = Modifier.height(4.dp))
        Text(
            text = compactDockhandHeadlineValue(stack.source?.takeIf { it.isNotBlank() } ?: stack.status),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )

        Spacer(modifier = Modifier.height(12.dp))
        DockhandActionButtons(
            isBusy = isRunningAction || isSavingCompose,
            onRefresh = onRefresh,
            onStart = { onAction(DockhandStackAction.START) },
            onStop = { onAction(DockhandStackAction.STOP) },
            onRestart = { onAction(DockhandStackAction.RESTART) },
        )

        when (detailState) {
            UiState.Loading, UiState.Idle -> {
                Spacer(modifier = Modifier.height(12.dp))
                Box(modifier = Modifier.fillMaxWidth().height(120.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator()
                }
            }
            is UiState.Error -> {
                Spacer(modifier = Modifier.height(12.dp))
                Text(
                    text = detailState.message,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            UiState.Offline -> {
                Spacer(modifier = Modifier.height(12.dp))
                Text(text = stringResource(R.string.error_server_unreachable))
            }
            is UiState.Success -> {
                val statusLabel = dockhandLabel(context, "status")
                val detailMap = dockhandDetailMap(detailState.data.rawDetails)
                val detailRows =
                    buildList {
                        add(statusLabel to detailState.data.stack.status)
                        add(
                            dockhandLabel(context, "services") to
                                detailState.data.stack.services
                                    .toString(),
                        )
                        detailState.data.stack.source?.takeIf { it.isNotBlank() }?.let {
                            add(dockhandLabel(context, "source") to compactDockhandValue(it))
                        }
                        detailMap["sourcetype"]?.takeIf { it.isNotBlank() }?.let {
                            add(dockhandLabel(context, "sourcetype") to compactDockhandValue(it))
                        }
                        detailState.data.stack.environmentId?.takeIf { it.isNotBlank() }?.let {
                            add(
                                dockhandLabel(context, "environment") to it,
                            )
                        }
                        detailMap["id"]?.takeIf { it.isNotBlank() }?.let { add(dockhandLabel(context, "id") to compactDockhandValue(it)) }
                    }
                val primaryRows = detailRows.take(4)
                val secondaryRows = detailRows.drop(4)
                val canEditCompose = composeIsEditable(detailState.data.compose)
                Spacer(modifier = Modifier.height(12.dp))
                SectionTitle(title = stringResource(R.string.dockhand_details), trailing = detailRows.size.toString())
                Spacer(modifier = Modifier.height(8.dp))
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    StatusBadge(
                        if (detailState.data.stack.status
                                .contains("run", true) ||
                            detailState.data.stack.status
                                .contains("up", true)
                        ) {
                            StatusTone.Ok
                        } else {
                            StatusTone.Unknown
                        },
                        detailState.data.stack.status,
                    )
                    Tag("${detailState.data.stack.services} ${stringResource(R.string.dockhand_containers)}")
                }
                Spacer(modifier = Modifier.height(8.dp))
                DockhandDetailGrid(rows = primaryRows)
                if (secondaryRows.isNotEmpty()) {
                    Spacer(modifier = Modifier.height(8.dp))
                    OutlinedButton(onClick = { showAdvancedDetails = !showAdvancedDetails }, shape = FieldShape) {
                        Text(
                            if (showAdvancedDetails) {
                                stringResource(R.string.dockhand_hide_extra_details)
                            } else {
                                stringResource(R.string.dockhand_show_more_details)
                            },
                        )
                    }
                }
                if (showAdvancedDetails && secondaryRows.isNotEmpty()) {
                    Spacer(modifier = Modifier.height(8.dp))
                    DockhandDetailGrid(rows = secondaryRows)
                }

                if (stackContainers.isNotEmpty()) {
                    Spacer(modifier = Modifier.height(12.dp))
                    SectionTitle(
                        title = stringResource(R.string.portainer_containers),
                        trailing = stackContainers.size.toString(),
                    )
                    Spacer(modifier = Modifier.height(8.dp))
                    stackContainers.forEach { container ->
                        Surface(
                            onClick = { onOpenContainer(container.id) },
                            shape = PanelShape,
                            color = MaterialTheme.colorScheme.surfaceContainerLow,
                            border = panelBorder(),
                        ) {
                            Row(
                                modifier =
                                    Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = 12.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = container.name,
                                        style = MaterialTheme.typography.titleSmall,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                    Text(
                                        text = container.image,
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                }
                                StatusMark(containerTone(container), container.state)
                                Spacer(modifier = Modifier.width(6.dp))
                                Icon(
                                    Icons.AutoMirrored.Filled.KeyboardArrowRight,
                                    contentDescription = null,
                                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                        }
                    }
                }

                Spacer(modifier = Modifier.height(12.dp))
                SectionTitle(title = stringResource(R.string.portainer_compose), trailing = null)
                if (isEditingCompose) {
                    Spacer(modifier = Modifier.height(8.dp))
                    OutlinedTextField(
                        value = composeDraft,
                        onValueChange = { composeDraft = it },
                        modifier =
                            Modifier
                                .fillMaxWidth()
                                .heightIn(min = 180.dp),
                        maxLines = 18,
                        shape = FieldShape,
                    )
                    Spacer(modifier = Modifier.height(8.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedButton(
                            onClick = {
                                isEditingCompose = false
                                composeDraft = detailState.data.compose
                            },
                            enabled = !isSavingCompose,
                            modifier = Modifier.weight(1f),
                            shape = FieldShape,
                        ) {
                            Text(stringResource(R.string.cancel))
                        }
                        Button(
                            onClick = {
                                onSaveCompose(composeDraft)
                                isEditingCompose = false
                            },
                            enabled = !isSavingCompose && composeDraft.isNotBlank(),
                            modifier = Modifier.weight(1f),
                            shape = FieldShape,
                        ) {
                            Text(stringResource(R.string.save))
                        }
                    }
                } else {
                    Spacer(modifier = Modifier.height(8.dp))
                    Surface(
                        shape = PanelShape,
                        color = MaterialTheme.colorScheme.surfaceContainerLow,
                        border = panelBorder(),
                    ) {
                        Column(
                            modifier =
                                Modifier
                                    .fillMaxWidth()
                                    .padding(Spacing.l),
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            if (detailState.data.compose.isNotBlank()) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Tag("YAML")
                                    OutlinedButton(
                                        onClick = {
                                            clipboardScope.launch {
                                                clipboard.setClipEntry(
                                                    ClipEntry(
                                                        ClipData.newPlainText(
                                                            context.getString(R.string.copy),
                                                            detailState.data.compose,
                                                        ),
                                                    ),
                                                )
                                            }
                                            Toast.makeText(context, context.getString(R.string.copy), Toast.LENGTH_SHORT).show()
                                        },
                                        shape = FieldShape,
                                    ) {
                                        Text(stringResource(R.string.copy))
                                    }
                                }
                            }
                            val composeScroll = rememberScrollState()
                            SelectionContainer {
                                Box(
                                    modifier =
                                        Modifier
                                            .fillMaxWidth()
                                            .heightIn(min = 160.dp, max = 280.dp)
                                            .verticalScroll(composeScroll),
                                ) {
                                    Text(
                                        text = detailState.data.compose.ifBlank { stringResource(R.string.not_available) },
                                        style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
                                        color = MaterialTheme.colorScheme.onSurface,
                                        modifier = Modifier.fillMaxWidth(),
                                    )
                                }
                            }
                        }
                    }
                    if (canEditCompose) {
                        Spacer(modifier = Modifier.height(8.dp))
                        OutlinedButton(onClick = { isEditingCompose = true }, enabled = !isSavingCompose, shape = FieldShape) {
                            Text(stringResource(R.string.edit))
                        }
                    }
                }
            }
        }
    }
}

private fun composeIsEditable(compose: String): Boolean {
    val normalized = compose.trim()
    if (normalized.isEmpty()) return false
    val lowered = normalized.lowercase()
    if (lowered == "-" || lowered == "n/a") return false
    if (lowered.startsWith("compose not available")) return false
    return true
}

@Composable
private fun DockhandScheduleDetailSheet(
    schedule: com.homelab.app.data.repository.DockhandScheduleItem?,
    detailState: UiState<com.homelab.app.data.repository.DockhandScheduleDetail>,
    activityItems: List<com.homelab.app.data.repository.DockhandActivityItem>,
    onRefresh: () -> Unit,
) {
    if (schedule == null) return
    val context = LocalContext.current
    val onlineLabel = stringResource(R.string.home_status_online)
    val disabledLabel = stringResource(R.string.dockhand_schedule_disabled)
    val relatedActivity =
        remember(schedule.id, schedule.name, activityItems) {
            val idNeedle = schedule.id.lowercase()
            val nameNeedle = schedule.name.lowercase()
            activityItems
                .filter { item ->
                    val haystack = "${item.action} ${item.target}".lowercase()
                    (nameNeedle.isNotBlank() && haystack.contains(nameNeedle)) ||
                        (idNeedle.isNotBlank() && haystack.contains(idNeedle))
                }.take(6)
        }

    LazyColumn(
        modifier =
            Modifier
                .fillMaxWidth()
                .heightIn(max = 560.dp),
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item {
            SectionHeader(schedule.name)
        }
        if (!schedule.schedule.isNullOrBlank()) {
            item {
                Text(
                    text = schedule.schedule,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
        item {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                StatusMark(
                    if (schedule.enabled) StatusTone.Ok else StatusTone.Unknown,
                    if (schedule.enabled) {
                        stringResource(
                            R.string.home_status_online,
                        )
                    } else {
                        stringResource(R.string.dockhand_schedule_disabled)
                    },
                )
                if (!schedule.nextRun.isNullOrBlank()) {
                    Tag(
                        stringResource(
                            R.string.dockhand_label_next_at,
                            formatDockhandDate(schedule.nextRun) ?: schedule.nextRun,
                        ),
                    )
                }
                if (!schedule.lastRun.isNullOrBlank()) {
                    Tag(
                        stringResource(
                            R.string.dockhand_label_last_at,
                            formatDockhandDate(schedule.lastRun) ?: schedule.lastRun,
                        ),
                    )
                }
            }
        }
        item {
            OutlinedButton(onClick = onRefresh, shape = FieldShape) {
                Icon(Icons.Default.Refresh, contentDescription = null)
                Spacer(modifier = Modifier.width(8.dp))
                Text(stringResource(R.string.refresh))
            }
        }

        when (detailState) {
            UiState.Loading, UiState.Idle ->
                item {
                    Box(modifier = Modifier.fillMaxWidth().height(120.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator()
                    }
                }
            is UiState.Error ->
                item {
                    Text(
                        text = detailState.message,
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            UiState.Offline -> item { Text(text = stringResource(R.string.error_server_unreachable)) }
            is UiState.Success -> {
                val statusLabel = dockhandLabel(context, "status")
                val detailMap = dockhandDetailMap(detailState.data.rawDetails)
                val detailRows =
                    buildList {
                        add(statusLabel to if (schedule.enabled) onlineLabel else disabledLabel)
                        (schedule.schedule ?: detailMap["cronexpression"] ?: detailMap["schedule"])
                            ?.takeIf { it.isNotBlank() }
                            ?.let { add(dockhandLabel(context, "schedule") to compactDockhandValue(it)) }
                        (formatDockhandDate(schedule.nextRun) ?: formatDockhandDate(detailMap["nextrun"]))
                            ?.let { add(dockhandLabel(context, "nextrun") to it) }
                        (formatDockhandDate(schedule.lastRun) ?: formatDockhandDate(detailMap["lastexecution"]))
                            ?.let { add(dockhandLabel(context, "lastrun") to it) }
                        detailMap["description"]?.takeIf { it.isNotBlank() }?.let {
                            add(dockhandLabel(context, "description") to compactDockhandValue(it))
                        }
                        detailMap["entityname"]?.takeIf { it.isNotBlank() && !it.equals(schedule.name, ignoreCase = true) }?.let {
                            add(dockhandLabel(context, "entityname") to compactDockhandValue(it))
                        }
                        dockhandBoolLabel(detailMap["issystem"], onlineLabel, disabledLabel)
                            ?.let { add(dockhandLabel(context, "issystem") to it) }
                        dockhandExecutionSummary(detailMap["recentexecutions"])
                            ?.let { add(dockhandLabel(context, "recentexecutions") to it) }
                    }

                item { SectionTitle(title = stringResource(R.string.dockhand_details), trailing = detailRows.size.toString()) }
                item { DockhandDetailGrid(rows = detailRows) }
            }
        }

        if (relatedActivity.isNotEmpty()) {
            item { SectionTitle(title = stringResource(R.string.dockhand_activity), trailing = relatedActivity.size.toString()) }
            items(relatedActivity, key = { it.id }) { item ->
                DockhandActivityCard(
                    item = item,
                    showRaw = false,
                )
            }
        }
    }
}

@Composable
private fun DockhandActionButtons(
    isBusy: Boolean,
    onRefresh: () -> Unit,
    onStart: () -> Unit,
    onStop: () -> Unit,
    onRestart: () -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            DockhandActionButton(
                label = stringResource(R.string.refresh),
                icon = Icons.Default.Refresh,
                tint = ServiceType.DOCKHAND.primaryColor,
                enabled = !isBusy,
                onClick = onRefresh,
                modifier = Modifier.weight(1f),
            )
            DockhandActionButton(
                label = stringResource(R.string.dockhand_action_start),
                icon = Icons.Default.PlayArrow,
                tint = StatusGreen,
                enabled = !isBusy,
                onClick = onStart,
                modifier = Modifier.weight(1f),
            )
            DockhandActionButton(
                label = stringResource(R.string.dockhand_action_restart),
                icon = Icons.Default.Refresh,
                tint = ServiceType.DOCKHAND.primaryColor,
                enabled = !isBusy,
                onClick = onRestart,
                modifier = Modifier.weight(1f),
            )
            DockhandActionButton(
                label = stringResource(R.string.dockhand_action_stop),
                icon = Icons.Default.Stop,
                tint = StatusRed,
                enabled = !isBusy,
                onClick = onStop,
                modifier = Modifier.weight(1f),
            )
        }
    }
}

@Composable
private fun DockhandActionButton(
    label: String,
    icon: ImageVector,
    tint: Color,
    enabled: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    ActionTile(icon = icon, label = label, onClick = onClick, modifier = modifier, tint = tint, enabled = enabled)
}

@Composable
private fun DockhandDetailGrid(rows: List<Pair<String, String>>) {
    HomelabPanel {
        SelectionContainer {
            PanelRows(rows) { (label, value) -> KeyValueRow(label, value, Modifier.padding(vertical = Spacing.xs)) }
        }
    }
}

@Composable
private fun DockhandLogViewer(
    logs: String,
    displayLogs: String,
    lineCount: Int,
    onCopy: () -> Unit,
) {
    val logScroll = rememberScrollState()
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
    ) {
        Column(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(Spacing.l),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (logs.isNotBlank()) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Tag(lineCount.toString())
                    OutlinedButton(onClick = onCopy, shape = FieldShape) {
                        Text(stringResource(R.string.copy))
                    }
                }
            }
            Box(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .heightIn(min = 96.dp, max = 176.dp)
                        .verticalScroll(logScroll),
            ) {
                SelectionContainer {
                    Text(
                        text = displayLogs.ifBlank { stringResource(R.string.not_available) },
                        style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace),
                        color = MaterialTheme.colorScheme.onSurface,
                    )
                }
            }
        }
    }
}

@Composable
private fun SectionTitle(
    title: String,
    trailing: String?,
) = SectionHeader(title, count = trailing)

@Composable
private fun PlaceholderCard(text: String) {
    HomelabPanel { PanelNote(text) }
}
