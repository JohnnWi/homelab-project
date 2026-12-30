package com.homelab.app.ui.proxmox
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.Article
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.proxmox.ProxmoxJournalLine
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.proxmox.components.ProxmoxEmptyState
import com.homelab.app.ui.theme.StatusOrange
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.servicePanelColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private fun journalCardColor(
    isDarkTheme: Boolean,
    accent: Color,
): Color = servicePanelColor(isDarkTheme, accent)

private val journalTimeFormat = java.text.SimpleDateFormat("HH:mm:ss", java.util.Locale.getDefault())

private fun formatTimestamp(timestamp: Double?): String {
    if (timestamp == null) return "--:--:--"
    val date = Date((timestamp * 1000).toLong())
    return journalTimeFormat.format(date)
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProxmoxJournalScreen(
    node: String,
    onNavigateBack: () -> Unit,
    viewModel: ProxmoxViewModel = hiltViewModel(),
) {
    val journalState by viewModel.journalState.collectAsStateWithLifecycle()
    val isDark = isThemeDark()
    val serviceColor = ServiceType.PROXMOX.primaryColor
    var isRefreshing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    val listState = rememberLazyListState()

    LaunchedEffect(node) {
        viewModel.fetchJournal(node, lastentries = 200)
    }

    fun refresh() {
        isRefreshing = true
        scope.launch {
            viewModel.fetchJournal(node, lastentries = 200)
            isRefreshing = false
        }
    }

    ServicePage(
        ServiceType.PROXMOX,
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.proxmox_journal_title, node)) },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = { refresh() }) {
                        Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
    ) { padding ->
        PullToRefreshBox(
            isRefreshing = isRefreshing,
            onRefresh = { refresh() },
            modifier = Modifier.padding(padding),
        ) {
            Box(modifier = Modifier.fillMaxSize()) {
                when (val state = journalState) {
                    is UiState.Idle -> {
                        LoadingScreen()
                    }
                    is UiState.Loading -> {
                        LoadingScreen()
                    }
                    is UiState.Error -> {
                        ErrorScreen(
                            message = state.message,
                            onRetry = { refresh() },
                        )
                    }
                    is UiState.Success -> {
                        val lines = state.data
                        if (lines.isEmpty()) {
                            ProxmoxEmptyState(
                                icon = Icons.AutoMirrored.Filled.Article,
                                title = stringResource(R.string.proxmox_no_journal),
                            )
                        } else {
                            LazyColumn(
                                state = listState,
                                contentPadding = PaddingValues(8.dp),
                                verticalArrangement = Arrangement.spacedBy(2.dp),
                            ) {
                                items(lines, key = { it.n ?: it.t?.toLong() ?: 0 }) { line ->
                                    JournalLineItem(
                                        line = line,
                                        formatTimestamp = { formatTimestamp(it) },
                                        isDark = isDark,
                                        accentColor = serviceColor,
                                    )
                                }
                            }
                        }
                    }
                    is UiState.Offline -> {
                        ErrorScreen(
                            message = stringResource(R.string.error_network),
                            onRetry = { refresh() },
                            isOffline = true,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun JournalLineItem(
    line: ProxmoxJournalLine,
    formatTimestamp: (Double?) -> String,
    isDark: Boolean,
    accentColor: Color,
) {
    Row(
        modifier =
            Modifier
                .fillMaxWidth()
                .background(
                    color = journalCardColor(isDark, accentColor),
                    shape = MaterialTheme.shapes.extraSmall,
                ).padding(horizontal = 12.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        // Timestamp
        Text(
            text = formatTimestamp(line.t),
            fontFamily = FontFamily.Monospace,
            color = accentColor,
            modifier = Modifier.width(72.dp),
            maxLines = 1,
            style = MaterialTheme.typography.bodySmall,
        )

        // Line number (optional)
        line.n?.let { n ->
            Text(
                text = "#$n",
                fontFamily = FontFamily.Monospace,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.width(48.dp),
                maxLines = 1,
                style = MaterialTheme.typography.bodySmall,
            )
        }

        // Log text
        val logText = line.text ?: ""
        val logColor =
            when {
                logText.contains(Regex("\\b(error|fail|critical|emergency|alert)\\b", RegexOption.IGNORE_CASE)) ->
                    MaterialTheme.colorScheme.error
                logText.contains(Regex("\\b(warn|warning)\\b", RegexOption.IGNORE_CASE)) ->
                    StatusOrange
                else -> MaterialTheme.colorScheme.onSurface
            }

        Text(
            text = logText,
            fontFamily = FontFamily.Monospace,
            color = logColor,
            modifier = Modifier.weight(1f),
            style = MaterialTheme.typography.bodySmall,
        )
    }
}
