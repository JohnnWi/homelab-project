package com.homelab.app.ui.pihole

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.AssistChip
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.pihole.PiholeQueryLogEntry
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.common.StateMessage
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.PanelRow
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusMark
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private enum class QueryLogStatusFilter(
    val labelRes: Int,
) {
    ALL(R.string.all),
    BLOCKED(R.string.pihole_filter_blocked),
    ALLOWED(R.string.pihole_filter_allowed),
}

private const val ALL_CLIENT = "__all__"

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PiholeQueryLogScreen(
    onNavigateBack: () -> Unit,
    viewModel: PiholeViewModel = hiltViewModel(),
) {
    val queriesState by viewModel.queriesState.collectAsStateWithLifecycle()
    val queryLog = (queriesState as? UiState.Success)?.data ?: emptyList()

    var searchText by remember { mutableStateOf("") }
    var statusFilter by remember { mutableStateOf(QueryLogStatusFilter.ALL) }
    var selectedClient by remember { mutableStateOf(ALL_CLIENT) }
    var clientMenuExpanded by remember { mutableStateOf(false) }

    val clients =
        remember(queryLog) {
            listOf(ALL_CLIENT) +
                queryLog
                    .map { it.client }
                    .filter { it.isNotBlank() && it != "unknown" }
                    .distinct()
                    .sorted()
        }
    LaunchedEffect(clients) {
        if (!clients.contains(selectedClient)) {
            selectedClient = ALL_CLIENT
        }
    }

    val filtered =
        remember(queryLog, searchText, statusFilter, selectedClient) {
            queryLog.filter { entry ->
                val matchesStatus =
                    when (statusFilter) {
                        QueryLogStatusFilter.ALL -> true
                        QueryLogStatusFilter.BLOCKED -> entry.isBlocked
                        QueryLogStatusFilter.ALLOWED -> !entry.isBlocked
                    }
                val matchesClient = selectedClient == ALL_CLIENT || entry.client == selectedClient
                val q = searchText.trim().lowercase()
                val matchesSearch = q.isEmpty() || entry.domain.lowercase().contains(q) || entry.client.lowercase().contains(q)
                matchesStatus && matchesClient && matchesSearch
            }
        }

    val lifecycleOwner = LocalLifecycleOwner.current
    LaunchedEffect(Unit) {
        lifecycleOwner.lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (isActive) {
                viewModel.fetchRecentQueries()
                delay(15_000L)
            }
        }
    }

    ServicePage(
        ServiceType.PIHOLE,
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.pihole_query_log)) },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
    ) { padding ->
        when (val state = queriesState) {
            is UiState.Loading, is UiState.Idle -> {
                LoadingScreen(Modifier.padding(padding))
            }
            is UiState.Error -> {
                ErrorScreen(
                    message = state.message,
                    onRetry = { viewModel.fetchRecentQueries() },
                    modifier = Modifier.padding(padding),
                )
            }
            is UiState.Offline -> {
                ErrorScreen(
                    message = "",
                    onRetry = { viewModel.fetchRecentQueries() },
                    isOffline = true,
                    modifier = Modifier.padding(padding),
                )
            }
            is UiState.Success -> {
                Column(
                    modifier =
                        Modifier
                            .fillMaxSize()
                            .padding(padding)
                            .padding(horizontal = 16.dp, vertical = 8.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    OutlinedTextField(
                        value = searchText,
                        onValueChange = { searchText = it },
                        modifier = Modifier.fillMaxWidth(),
                        label = { Text(stringResource(R.string.pihole_filter_search)) },
                        singleLine = true,
                        shape = FieldShape,
                    )

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        QueryLogStatusFilter.entries.forEach { filter ->
                            FilterChip(
                                selected = statusFilter == filter,
                                onClick = { statusFilter = filter },
                                label = { Text(stringResource(filter.labelRes)) },
                            )
                        }
                    }

                    Box {
                        AssistChip(
                            onClick = { clientMenuExpanded = true },
                            label = {
                                Text(
                                    stringResource(
                                        R.string.pihole_filter_client,
                                        if (selectedClient ==
                                            ALL_CLIENT
                                        ) {
                                            stringResource(R.string.all)
                                        } else {
                                            selectedClient
                                        },
                                    ),
                                )
                            },
                        )
                        DropdownMenu(
                            expanded = clientMenuExpanded,
                            onDismissRequest = { clientMenuExpanded = false },
                        ) {
                            clients.forEach { client ->
                                DropdownMenuItem(
                                    text = { Text(if (client == ALL_CLIENT) stringResource(R.string.all) else client) },
                                    onClick = {
                                        selectedClient = client
                                        clientMenuExpanded = false
                                    },
                                )
                            }
                        }
                    }

                    if (filtered.isEmpty()) {
                        StateMessage(icon = Icons.Default.Search, title = stringResource(R.string.pihole_no_query_results))
                    } else {
                        LazyColumn(
                            modifier = Modifier.fillMaxSize(),
                            contentPadding = PaddingValues(bottom = 16.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            items(filtered, key = { it.id }) { entry ->
                                QueryLogRow(entry = entry)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun QueryLogRow(entry: PiholeQueryLogEntry) {
    PanelCard {
        PanelRow(
            title = entry.domain,
            detail = "${entry.client} · ${formatUnix(entry.timestamp)}",
            modifier = Modifier.padding(horizontal = Spacing.l, vertical = Spacing.xs),
            trailing = {
                StatusMark(
                    tone = if (entry.isBlocked) StatusTone.Error else StatusTone.Ok,
                    label = localizedStatus(entry.status),
                )
            },
        )
    }
}

private fun formatUnix(ts: Long): String {
    val formatter = SimpleDateFormat("dd MMM HH:mm:ss", Locale.getDefault())
    return formatter.format(Date(ts * 1000))
}

@Composable
private fun localizedStatus(raw: String): String =
    when (raw.lowercase()) {
        "blocked" -> stringResource(R.string.pihole_filter_blocked)
        "allowed" -> stringResource(R.string.pihole_filter_allowed)
        "cached" -> stringResource(R.string.pihole_cached)
        else -> raw.replaceFirstChar { if (it.isLowerCase()) it.titlecase(Locale.getDefault()) else it.toString() }
    }
