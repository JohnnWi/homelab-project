package com.homelab.app.ui.vikunja

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.repository.VikunjaDashboardSnapshot
import com.homelab.app.data.repository.VikunjaProject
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
import java.text.DateFormat

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun VikunjaDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: VikunjaViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val accent = ServiceType.VIKUNJA.primaryColor

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_vikunja),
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
                    VikunjaContent(
                        data = state.data,
                        busy = isRefreshing,
                        viewModel = viewModel,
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
private fun VikunjaContent(
    data: VikunjaDashboardSnapshot,
    busy: Boolean,
    viewModel: VikunjaViewModel,
    instances: List<com.homelab.app.domain.model.ServiceInstance>,
    selectedInstanceId: String,
    onInstanceSelected: (com.homelab.app.domain.model.ServiceInstance) -> Unit,
) {
    val formatter = remember { DateFormat.getDateTimeInstance() }
    val accent = ServiceType.VIKUNJA.primaryColor
    val numbers = remember { java.text.NumberFormat.getIntegerInstance() }
    val writable = remember(data) { data.projects.filterNot { it.archived } }
    var adding by rememberSaveable { mutableStateOf(false) }
    if (adding && writable.isNotEmpty()) {
        AddTaskDialog(writable, busy, onDismiss = { adding = false }) { id, title ->
            adding = false
            viewModel.addTask(id, title)
        }
    }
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
                label = stringResource(R.string.vikunja_instance),
            )
        }
        item {
            HomelabPanel(accent = accent) {
                KeyValueRow(stringResource(R.string.vikunja_version), data.version)
                if (data.forbidden) {
                    PanelNote(stringResource(R.string.vikunja_permissions))
                } else {
                    KeyValueRow(stringResource(R.string.vikunja_projects), numbers.format(data.projects.size))
                    KeyValueRow(stringResource(R.string.vikunja_open), numbers.format(data.openCount))
                    Button(onClick = { adding = true }, enabled = !busy && writable.isNotEmpty()) {
                        Text(stringResource(R.string.vikunja_add))
                    }
                    if (data.openCount == 0) PanelNote(stringResource(R.string.vikunja_empty))
                }
            }
        }
        data.projects.forEach { project ->
            val records = data.tasks[project.id].orEmpty()
            if (records.isNotEmpty()) {
                item { Text(project.title, style = MaterialTheme.typography.titleMedium) }
                items(records.size) { index ->
                    val record = records[index]
                    val task = record.task
                    HomelabPanel(accent = accent) {
                        Row(
                            Modifier
                                .fillMaxWidth()
                                .toggleable(
                                    value = task.done,
                                    enabled = !busy,
                                    role = Role.Checkbox,
                                    onValueChange = { viewModel.setDone(record, it) },
                                ).heightIn(min = 48.dp),
                            verticalAlignment = androidx.compose.ui.Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(Spacing.m),
                        ) {
                            Checkbox(checked = task.done, onCheckedChange = null, enabled = !busy)
                            Column {
                                Text(task.title)
                                task.dueDate?.let { PanelNote(formatter.format(java.util.Date.from(it))) }
                                if (task.priority > 0) PanelNote(stringResource(R.string.vikunja_priority, task.priority))
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AddTaskDialog(
    projects: List<VikunjaProject>,
    busy: Boolean,
    onDismiss: () -> Unit,
    onAdd: (Long, String) -> Unit,
) {
    var selected by rememberSaveable { mutableStateOf(projects.first().id) }
    val project = projects.firstOrNull { it.id == selected } ?: projects.first()
    var expanded by remember { mutableStateOf(false) }
    var title by rememberSaveable { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.vikunja_add)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s)) {
                Text(stringResource(R.string.vikunja_project))
                Box {
                    OutlinedButton(onClick = { expanded = true }) { Text(project.title) }
                    DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
                        projects.forEach {
                            DropdownMenuItem(text = { Text(it.title) }, onClick = {
                                selected = it.id
                                expanded = false
                            })
                        }
                    }
                }
                OutlinedTextField(
                    value = title,
                    onValueChange = { title = it },
                    singleLine = true,
                    label = { Text(stringResource(R.string.vikunja_title)) },
                )
            }
        },
        confirmButton = {
            TextButton(enabled = !busy && title.isNotBlank(), onClick = { onAdd(project.id, title) }) {
                Text(stringResource(R.string.vikunja_add))
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}
