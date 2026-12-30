package com.homelab.app.ui.paperless

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.repository.PaperlessDashboardSnapshot
import com.homelab.app.data.repository.PaperlessNames
import com.homelab.app.data.repository.PaperlessPanel
import com.homelab.app.data.repository.dataOrNull
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.KeyValueRow
import com.homelab.app.ui.components.MetricGrid
import com.homelab.app.ui.components.PanelNote
import com.homelab.app.ui.components.PanelRow
import com.homelab.app.ui.components.PanelRows
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.labelOf
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.servicePageBrush
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import java.text.NumberFormat
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PaperlessDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: PaperlessViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val accent = ServiceType.PAPERLESS.primaryColor

    val snackbar = remember { SnackbarHostState() }
    LaunchedEffect(viewModel) {
        viewModel.actionMessages.collect { snackbar.showSnackbar(it) }
    }
    Scaffold(
        snackbarHost = { SnackbarHost(snackbar) },
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_paperless),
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
                        if (isRefreshing) {
                            CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp, color = accent)
                        } else {
                            Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                        }
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
        containerColor = MaterialTheme.colorScheme.background,
    ) { paddingValues ->
        Box(
            modifier =
                Modifier
                    .fillMaxSize()
                    .background(servicePageBrush(isThemeDark(), accent))
                    .padding(paddingValues),
        ) {
            when (val state = uiState) {
                UiState.Loading, UiState.Idle -> {
                    LoadingScreen()
                }
                is UiState.Error ->
                    ErrorScreen(
                        message = state.message,
                        onRetry = state.retryAction ?: { viewModel.fetchDashboard(forceLoading = true) },
                    )
                UiState.Offline ->
                    ErrorScreen(
                        message = stringResource(R.string.error_network),
                        onRetry = { viewModel.fetchDashboard(forceLoading = true) },
                        isOffline = true,
                    )
                is UiState.Success ->
                    PaperlessContent(
                        data = state.data,
                        enabled = !isRefreshing,
                        onCorrespondent = viewModel::assignCorrespondent,
                        onType = viewModel::assignDocumentType,
                        onReprocess = viewModel::reprocess,
                        instances = instances,
                        selectedInstanceId = viewModel.instanceId,
                        onInstanceSelected = {
                            viewModel.setPreferredInstance(it.id)
                            onNavigateToInstance(it.id)
                        },
                    )
            }
        }
    }
}

private const val MAX_FILE_TYPES = 5

@Composable
private fun PaperlessContent(
    data: PaperlessDashboardSnapshot,
    enabled: Boolean,
    onCorrespondent: (Long, Long) -> Unit,
    onType: (Long, Long) -> Unit,
    onReprocess: (Long) -> Unit,
    instances: List<com.homelab.app.domain.model.ServiceInstance>,
    selectedInstanceId: String,
    onInstanceSelected: (com.homelab.app.domain.model.ServiceInstance) -> Unit,
) {
    val numbers = remember { NumberFormat.getIntegerInstance() }
    val dates = remember { DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM) }

    fun count(value: Long?): String = value?.let { numbers.format(it) } ?: "—"

    val statistics = data.statistics
    val tags =
        data.tags
            .dataOrNull()
            ?.names
            .orEmpty()
    val correspondents =
        data.correspondents
            .dataOrNull()
            ?.names
            .orEmpty()
    val documentTypes =
        data.documentTypes
            .dataOrNull()
            ?.names
            .orEmpty()

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(Spacing.l),
        verticalArrangement = Arrangement.spacedBy(Spacing.m),
    ) {
        item {
            ServiceInstancePicker(
                instances = instances,
                selectedInstanceId = selectedInstanceId,
                onInstanceSelected = onInstanceSelected,
                label = stringResource(R.string.paperless_instance),
            )
        }
        item {
            PaperlessCard(stringResource(R.string.paperless_statistics)) {
                MetricGrid(
                    listOf(
                        labelOf(R.string.paperless_total_count) to count(statistics.total),
                        labelOf(R.string.paperless_inbox_count) to count(statistics.inbox),
                        labelOf(R.string.paperless_characters_count) to count(statistics.characters),
                    ),
                )
            }
        }
        if (statistics.fileTypes.isNotEmpty()) {
            item {
                PaperlessCard(stringResource(R.string.paperless_file_types)) {
                    statistics.fileTypes.take(MAX_FILE_TYPES).forEach { type ->
                        KeyValueRow(type.mimeType, count(type.count))
                    }
                }
            }
        }
        item {
            PaperlessCard(stringResource(R.string.paperless_organization)) {
                PaperlessCountRow(stringResource(R.string.paperless_tags), data.tags, ::count)
                PaperlessCountRow(stringResource(R.string.paperless_correspondents), data.correspondents, ::count)
                PaperlessCountRow(stringResource(R.string.paperless_document_types), data.documentTypes, ::count)
            }
        }
        item {
            PaperlessCard(stringResource(R.string.paperless_recent)) {
                PaperlessPanelContent(data.documents) { list ->
                    if (list.isEmpty()) {
                        PanelNote(stringResource(R.string.paperless_no_documents))
                    } else {
                        PanelRows(list) { document ->
                            // Ids without a readable name (missing permission or very long lists) are left out.
                            val correspondent =
                                document.correspondentId
                                    ?.let { correspondents[it] }
                                    ?.let { stringResource(R.string.paperless_correspondent, it) }
                            val type =
                                document.documentTypeId
                                    ?.let { documentTypes[it] }
                                    ?.let { stringResource(R.string.paperless_document_type, it) }
                            val tagNames =
                                document.tagIds
                                    .mapNotNull { tags[it] }
                                    .takeIf { it.isNotEmpty() }
                                    ?.let { stringResource(R.string.paperless_document_tags, it.joinToString(" · ")) }
                            PanelRow(
                                title = document.title,
                                detail = listOfNotNull(correspondent, type, tagNames).joinToString("\n"),
                                detailLines = 4,
                                trailing = {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        document.created?.let {
                                            Text(
                                                it.format(dates),
                                                style = MaterialTheme.typography.labelMedium,
                                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                            )
                                        }
                                        DocumentMenu(
                                            document.id,
                                            enabled,
                                            correspondents,
                                            documentTypes,
                                            onCorrespondent,
                                            onType,
                                            onReprocess,
                                        )
                                    }
                                },
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun PaperlessCountRow(
    label: String,
    panel: PaperlessPanel<PaperlessNames>,
    format: (Long?) -> String,
) {
    KeyValueRow(label, format(panel.dataOrNull()?.count))
    if (panel !is PaperlessPanel.Available) PaperlessPanelContent(panel) {}
}

@Composable
private fun PaperlessCard(
    title: String,
    content: @Composable ColumnScope.() -> Unit,
) {
    HomelabPanel(title = title, accent = ServiceType.PAPERLESS.primaryColor, contentSpacing = Spacing.xs, content = content)
}

@Composable
private fun <T> PaperlessPanelContent(
    panel: PaperlessPanel<T>,
    content: @Composable (T) -> Unit,
) {
    when (panel) {
        is PaperlessPanel.Available -> content(panel.data)
        PaperlessPanel.Forbidden -> PanelNote(stringResource(R.string.paperless_forbidden))
        PaperlessPanel.Failed -> PanelNote(stringResource(R.string.paperless_failed))
    }
}

private enum class DocumentMenuPage { Actions, Correspondents, Types }

@Composable
private fun DocumentMenu(
    id: Long,
    enabled: Boolean,
    correspondents: Map<Long, String>,
    types: Map<Long, String>,
    onCorrespondent: (Long, Long) -> Unit,
    onType: (Long, Long) -> Unit,
    onReprocess: (Long) -> Unit,
) {
    var page by remember(id, enabled) { mutableStateOf<DocumentMenuPage?>(null) }
    Box {
        IconButton(enabled = enabled, onClick = { page = DocumentMenuPage.Actions }) {
            Icon(Icons.Default.MoreVert, stringResource(R.string.proxmox_actions))
        }
        DropdownMenu(expanded = page != null, onDismissRequest = { page = null }) {
            when (page) {
                DocumentMenuPage.Actions -> {
                    if (correspondents.isNotEmpty()) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.paperless_assign_correspondent)) },
                            onClick = { page = DocumentMenuPage.Correspondents },
                        )
                    }
                    if (types.isNotEmpty()) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.paperless_assign_type)) },
                            onClick = { page = DocumentMenuPage.Types },
                        )
                    }
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.paperless_reprocess)) },
                        onClick = {
                            page = null
                            onReprocess(id)
                        },
                    )
                }
                DocumentMenuPage.Correspondents, DocumentMenuPage.Types -> {
                    val isCorrespondent = page == DocumentMenuPage.Correspondents
                    val names = if (isCorrespondent) correspondents else types
                    names.forEach { (value, name) ->
                        DropdownMenuItem(
                            text = { Text(name) },
                            onClick = {
                                page = null
                                if (isCorrespondent) onCorrespondent(id, value) else onType(id, value)
                            },
                        )
                    }
                }
                null -> Unit
            }
        }
    }
}
