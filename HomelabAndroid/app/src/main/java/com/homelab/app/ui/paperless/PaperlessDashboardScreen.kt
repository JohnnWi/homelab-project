package com.homelab.app.ui.paperless

import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.remember
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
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
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.theme.primaryColor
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
    viewModel: PaperlessViewModel = hiltViewModel()
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val accent = ServiceType.PAPERLESS.primaryColor

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_paperless),
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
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
                colors = TopAppBarDefaults.topAppBarColors(containerColor = MaterialTheme.colorScheme.background)
            )
        },
        containerColor = MaterialTheme.colorScheme.background
    ) { paddingValues ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(paddingValues)
        ) {
            when (val state = uiState) {
                UiState.Loading, UiState.Idle -> {
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = accent)
                    }
                }
                is UiState.Error -> ErrorScreen(
                    message = state.message,
                    onRetry = state.retryAction ?: { viewModel.fetchDashboard(forceLoading = true) }
                )
                UiState.Offline -> ErrorScreen(
                    message = stringResource(R.string.error_network),
                    onRetry = { viewModel.fetchDashboard(forceLoading = true) },
                    isOffline = true
                )
                is UiState.Success -> PaperlessContent(
                    data = state.data,
                    instances = instances,
                    selectedInstanceId = viewModel.instanceId,
                    onInstanceSelected = {
                        viewModel.setPreferredInstance(it.id)
                        onNavigateToInstance(it.id)
                    }
                )
            }
        }
    }
}

private const val MAX_FILE_TYPES = 5

@Composable
private fun PaperlessContent(
    data: PaperlessDashboardSnapshot,
    instances: List<com.homelab.app.domain.model.ServiceInstance>,
    selectedInstanceId: String,
    onInstanceSelected: (com.homelab.app.domain.model.ServiceInstance) -> Unit
) {
    val numbers = remember { NumberFormat.getIntegerInstance() }
    val dates = remember { DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM) }
    fun count(value: Long?): String = value?.let { numbers.format(it) } ?: "—"

    val statistics = data.statistics
    val tags = data.tags.dataOrNull()?.names.orEmpty()
    val correspondents = data.correspondents.dataOrNull()?.names.orEmpty()
    val documentTypes = data.documentTypes.dataOrNull()?.names.orEmpty()

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(20.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            ServiceInstancePicker(
                instances = instances,
                selectedInstanceId = selectedInstanceId,
                onInstanceSelected = onInstanceSelected,
                label = stringResource(R.string.paperless_instance)
            )
        }
        item {
            PaperlessCard(stringResource(R.string.paperless_statistics)) {
                Text(
                    stringResource(R.string.paperless_total_count, count(statistics.total)),
                    style = MaterialTheme.typography.titleLarge
                )
                Text(stringResource(R.string.paperless_inbox_count, count(statistics.inbox)))
                Text(stringResource(R.string.paperless_characters_count, count(statistics.characters)))
            }
        }
        if (statistics.fileTypes.isNotEmpty()) {
            item {
                PaperlessCard(stringResource(R.string.paperless_file_types)) {
                    statistics.fileTypes.take(MAX_FILE_TYPES).forEach { type ->
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            Text(
                                type.mimeType,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f)
                            )
                            Text(count(type.count), fontWeight = FontWeight.SemiBold)
                        }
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
            PaperlessSectionTitle(stringResource(R.string.paperless_recent))
            PaperlessPanelContent(data.documents) { list ->
                if (list.isEmpty()) {
                    Text(stringResource(R.string.paperless_no_documents), style = MaterialTheme.typography.bodySmall)
                }
            }
        }
        items(data.documents.dataOrNull().orEmpty(), key = { "document-${it.id}" }) { document ->
            PaperlessCard(document.title) {
                document.created?.let { Text(it.format(dates), style = MaterialTheme.typography.bodySmall) }
                // Ids without a readable name (missing permission or very long lists) are left out.
                document.correspondentId?.let { correspondents[it] }?.let {
                    Text(stringResource(R.string.paperless_correspondent, it))
                }
                document.documentTypeId?.let { documentTypes[it] }?.let {
                    Text(stringResource(R.string.paperless_document_type, it))
                }
                val tagNames = document.tagIds.mapNotNull { tags[it] }
                if (tagNames.isNotEmpty()) {
                    Text(
                        stringResource(R.string.paperless_document_tags, tagNames.joinToString(" · ")),
                        style = MaterialTheme.typography.bodySmall
                    )
                }
            }
        }
    }
}

@Composable
private fun PaperlessCountRow(label: String, panel: PaperlessPanel<PaperlessNames>, format: (Long?) -> String) {
    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(label, modifier = Modifier.weight(1f))
        Text(format(panel.dataOrNull()?.count), fontWeight = FontWeight.SemiBold)
    }
    if (panel !is PaperlessPanel.Available) PaperlessPanelContent(panel) {}
}

@Composable
private fun PaperlessSectionTitle(text: String) {
    Text(text, style = MaterialTheme.typography.titleMedium, color = ServiceType.PAPERLESS.primaryColor)
}

@Composable
private fun PaperlessCard(title: String, content: @Composable ColumnScope.() -> Unit) {
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLow) {
        Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            PaperlessSectionTitle(title)
            content()
        }
    }
}

@Composable
private fun <T> PaperlessPanelContent(panel: PaperlessPanel<T>, content: @Composable (T) -> Unit) {
    when (panel) {
        is PaperlessPanel.Available -> content(panel.data)
        PaperlessPanel.Forbidden -> Text(stringResource(R.string.paperless_forbidden), style = MaterialTheme.typography.bodySmall)
        PaperlessPanel.Failed -> Text(stringResource(R.string.paperless_failed), style = MaterialTheme.typography.bodySmall)
    }
}
