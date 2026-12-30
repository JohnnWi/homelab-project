package com.homelab.app.ui.audiobookshelf

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.repository.AudiobookshelfDashboardSnapshot
import com.homelab.app.data.repository.AudiobookshelfPanel
import com.homelab.app.data.repository.SHELF_LIBRARY_LIMIT
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.KeyValueRow
import com.homelab.app.ui.components.PanelNote
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.servicePageBrush
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import java.text.NumberFormat

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AudiobookshelfDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: AudiobookshelfViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val accent = ServiceType.AUDIOBOOKSHELF.primaryColor

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_audiobookshelf),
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
                    AudiobookshelfContent(
                        data = state.data,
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

@Composable
private fun AudiobookshelfContent(
    data: AudiobookshelfDashboardSnapshot,
    instances: List<com.homelab.app.domain.model.ServiceInstance>,
    selectedInstanceId: String,
    onInstanceSelected: (com.homelab.app.domain.model.ServiceInstance) -> Unit,
) {
    val numbers = remember { NumberFormat.getIntegerInstance() }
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
                label = stringResource(R.string.audiobookshelf_instance),
            )
        }
        item {
            LibraryPanel(R.string.audiobookshelf_libraries, data.libraries) { libraries ->
                if (libraries.isEmpty()) PanelNote(stringResource(R.string.audiobookshelf_empty))
                if (libraries.size > SHELF_LIBRARY_LIMIT) PanelNote(stringResource(R.string.audiobookshelf_limit))
                libraries.forEach { library ->
                    val type =
                        stringResource(
                            if (library.type ==
                                "book"
                            ) {
                                R.string.audiobookshelf_books
                            } else {
                                R.string.audiobookshelf_podcasts
                            },
                        )
                    KeyValueRow(library.name, "$type · " + (library.count?.let { numbers.format(it) } ?: "—"))
                }
            }
        }
        item {
            LibraryPanel(R.string.audiobookshelf_recent, data.recent) { items ->
                if (items.isEmpty()) PanelNote(stringResource(R.string.audiobookshelf_empty))
                items.forEach { KeyValueRow(it.title, it.library) }
            }
        }
        item {
            LibraryPanel(R.string.audiobookshelf_progress, data.progress) {
                KeyValueRow(stringResource(R.string.audiobookshelf_items), numbers.format(it))
            }
        }
    }
}

@Composable
private fun <T> LibraryPanel(
    title: Int,
    result: AudiobookshelfPanel<T>,
    content: @Composable (T) -> Unit,
) {
    HomelabPanel(title = stringResource(title), accent = ServiceType.AUDIOBOOKSHELF.primaryColor, contentSpacing = Spacing.xs) {
        when (result) {
            is AudiobookshelfPanel.Available -> content(result.data)
            AudiobookshelfPanel.Forbidden -> PanelNote(stringResource(R.string.error_forbidden))
            AudiobookshelfPanel.Failed -> PanelNote(stringResource(R.string.error_network))
        }
    }
}
