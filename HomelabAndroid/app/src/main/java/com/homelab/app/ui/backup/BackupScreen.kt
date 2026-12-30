package com.homelab.app.ui.backup

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.*
import androidx.compose.material3.OutlinedButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.hilt.navigation.compose.hiltViewModel
import com.homelab.app.R
import com.homelab.app.domain.model.BackupServiceTypeMapper
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.Notice
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.PanelNote
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.ChipShape
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.util.ServiceType
import kotlinx.coroutines.delay
import java.io.ByteArrayOutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private const val MAX_BACKUP_BYTES = 32 * 1024 * 1024

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun BackupScreen(
    onNavigateBack: () -> Unit,
    viewModel: BackupViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsState()
    val exportData by viewModel.exportDataEvent.collectAsState()
    val instancesByType by viewModel.instancesByType.collectAsState()
    val selectedExportTypes by viewModel.selectedExportTypes.collectAsState()
    val selectedImportTypes by viewModel.selectedImportTypes.collectAsState()
    val rememberSelection by viewModel.rememberSelection.collectAsState()
    val context = LocalContext.current

    val configuredTypes =
        remember(instancesByType) {
            (ServiceType.homeTypes + ServiceType.arrStackTypes)
                .distinct()
                .filter { instancesByType[it].orEmpty().isNotEmpty() }
        }
    val configuredTypeSet = remember(configuredTypes) { configuredTypes.toSet() }
    val homeTypeSet = remember(configuredTypes) { configuredTypes.filter { it.isHomeService }.toSet() }
    val arrTypeSet = remember(configuredTypes) { configuredTypes.filter { it.isArrStack }.toSet() }
    val exportableTypes =
        remember {
            ServiceType.homeTypes.plus(ServiceType.arrStackTypes).distinct()
        }
    val selectedInstanceCount =
        remember(instancesByType, selectedExportTypes) {
            instancesByType.entries.sumOf { (type, instances) ->
                if (selectedExportTypes.contains(type)) instances.size else 0
            }
        }

    val exportLauncher =
        rememberLauncherForActivityResult(
            contract = ActivityResultContracts.CreateDocument("application/octet-stream"),
        ) { uri: Uri? ->
            uri?.let {
                val data = exportData
                if (data != null) {
                    try {
                        checkNotNull(context.contentResolver.openOutputStream(it)).use { out ->
                            out.write(data)
                        }
                    } catch (e: Exception) {
                        viewModel.onDocumentError(R.string.backupWriteError)
                    } finally {
                        viewModel.onExportDataConsumed()
                    }
                }
            } ?: viewModel.onExportDataConsumed()
        }

    LaunchedEffect(exportData) {
        if (exportData != null) {
            val dateStr = SimpleDateFormat("yyyyMMdd_HHmm", Locale.US).format(Date())
            exportLauncher.launch("homelab_backup_$dateStr.homelab")
        }
    }

    val importLauncher =
        rememberLauncherForActivityResult(
            contract = ActivityResultContracts.OpenDocument(),
        ) { uri: Uri? ->
            uri?.let {
                try {
                    val bytes =
                        checkNotNull(context.contentResolver.openInputStream(it)).use { input ->
                            val output = ByteArrayOutputStream()
                            val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                            while (true) {
                                val remaining = MAX_BACKUP_BYTES - output.size()
                                val count = input.read(buffer, 0, minOf(buffer.size, remaining + 1))
                                if (count == -1) break
                                if (count > remaining) {
                                    viewModel.onDocumentError(R.string.backup_file_too_large)
                                    return@let
                                }
                                output.write(buffer, 0, count)
                            }
                            output.toByteArray()
                        }
                    viewModel.onFileSelectedForImport(bytes)
                } catch (e: Exception) {
                    viewModel.onDocumentError(R.string.backupReadError)
                }
            }
        }

    var showExportPasswordDialog by remember { mutableStateOf(false) }
    var passwordInput by remember { mutableStateOf("") }
    var passwordConfirm by remember { mutableStateOf("") }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.backupTitle)) },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.close))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
    ) { padding ->
        Column(
            modifier =
                Modifier
                    .fillMaxSize()
                    .padding(padding)
                    .verticalScroll(rememberScrollState())
                    .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            // Info Card
            HomelabPanel(title = stringResource(R.string.backupInfoTitle), icon = Icons.Default.Lock) {
                PanelNote(stringResource(R.string.backupInfoDesc))
            }

            // Export Section
            PanelCard {
                Column(modifier = Modifier.padding(16.dp)) {
                    Text(
                        text = stringResource(R.string.backupExportTitle),
                        style = MaterialTheme.typography.titleMedium,
                    )
                    Spacer(modifier = Modifier.height(12.dp))

                    Text(
                        text = stringResource(R.string.backupSelectionTitle),
                        style = MaterialTheme.typography.labelLarge,
                    )
                    Text(
                        text = stringResource(R.string.backupSelectionSubtitle),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(modifier = Modifier.height(12.dp))

                    Surface(
                        shape = TileShape,
                        color = MaterialTheme.colorScheme.surfaceContainer,
                        modifier = Modifier.fillMaxWidth(),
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
                                    text = stringResource(R.string.backupRememberSelectionTitle),
                                    style = MaterialTheme.typography.labelLarge,
                                )
                                Text(
                                    text = stringResource(R.string.backupRememberSelectionSubtitle),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                            Switch(
                                checked = rememberSelection,
                                onCheckedChange = viewModel::setRememberSelection,
                            )
                        }
                    }
                    Spacer(modifier = Modifier.height(16.dp))

                    if (configuredTypes.isEmpty()) {
                        PanelNote(stringResource(R.string.backupSelectionEmpty))
                    }

                    FlowRow(
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        BackupSelectionChip(
                            label = stringResource(R.string.backupSelectionAll),
                            selected = configuredTypeSet.isNotEmpty() && selectedExportTypes.containsAll(configuredTypeSet),
                            enabled = configuredTypeSet.isNotEmpty(),
                            onClick = viewModel::toggleAllExportTypes,
                        )
                        BackupSelectionChip(
                            label = stringResource(R.string.backupSelectionHome),
                            selected = homeTypeSet.isNotEmpty() && selectedExportTypes.containsAll(homeTypeSet),
                            enabled = homeTypeSet.isNotEmpty(),
                            onClick = viewModel::toggleHomeExportTypes,
                        )
                        BackupSelectionChip(
                            label = stringResource(R.string.backupSelectionArr),
                            selected = arrTypeSet.isNotEmpty() && selectedExportTypes.containsAll(arrTypeSet),
                            enabled = arrTypeSet.isNotEmpty(),
                            onClick = viewModel::toggleArrExportTypes,
                        )
                    }

                    Spacer(modifier = Modifier.height(12.dp))

                    FlowRow(
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        exportableTypes.forEach { type ->
                            BackupSelectionChip(
                                selected = selectedExportTypes.contains(type),
                                enabled = configuredTypeSet.contains(type),
                                onClick = { viewModel.toggleExportType(type) },
                                label = backupServiceDisplayName(type),
                            )
                        }
                    }

                    Spacer(modifier = Modifier.height(8.dp))
                    Text(
                        text = stringResource(R.string.backupSelectionSelectedCount, selectedInstanceCount),
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(modifier = Modifier.height(12.dp))

                    Button(
                        onClick = {
                            passwordInput = ""
                            passwordConfirm = ""
                            showExportPasswordDialog = true
                        },
                        modifier = Modifier.fillMaxWidth(),
                        enabled = configuredTypes.isNotEmpty() && selectedExportTypes.isNotEmpty(),
                        shape = FieldShape,
                    ) {
                        Text(stringResource(R.string.backupExportAction))
                    }
                }
            }

            // Import Section
            PanelCard {
                Column(modifier = Modifier.padding(16.dp)) {
                    Text(
                        text = stringResource(R.string.backupImportTitle),
                        style = MaterialTheme.typography.titleMedium,
                    )
                    Spacer(modifier = Modifier.height(8.dp))
                    Text(
                        text = stringResource(R.string.backupImportDesc),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(modifier = Modifier.height(16.dp))
                    OutlinedButton(
                        onClick = { importLauncher.launch(arrayOf("*/*")) },
                        modifier = Modifier.fillMaxWidth(),
                        shape = FieldShape,
                    ) {
                        Text(stringResource(R.string.backupImportAction))
                    }
                }
            }
        }
    }

    // Dialogs
    if (showExportPasswordDialog) {
        AlertDialog(
            onDismissRequest = { showExportPasswordDialog = false },
            title = { Text(stringResource(R.string.backupExportTitle)) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(stringResource(R.string.backupPasswordDesc))
                    OutlinedTextField(
                        value = passwordInput,
                        onValueChange = { passwordInput = it },
                        label = { Text(stringResource(R.string.backupPasswordPlaceholder)) },
                        visualTransformation = PasswordVisualTransformation(),
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                        shape = FieldShape,
                    )
                    OutlinedTextField(
                        value = passwordConfirm,
                        onValueChange = { passwordConfirm = it },
                        label = { Text(stringResource(R.string.backupPasswordConfirm)) },
                        visualTransformation = PasswordVisualTransformation(),
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                        isError = passwordInput.isNotEmpty() && passwordConfirm.isNotEmpty() && passwordInput != passwordConfirm,
                        shape = FieldShape,
                    )
                    if (passwordInput.isNotEmpty() && passwordInput.length < 6) {
                        Text(
                            text = stringResource(R.string.backupPasswordTooShort),
                            color = MaterialTheme.colorScheme.error,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    } else if (passwordInput.isNotEmpty() && passwordConfirm.isNotEmpty() && passwordInput != passwordConfirm) {
                        Text(
                            text = stringResource(R.string.backupPasswordMismatch),
                            color = MaterialTheme.colorScheme.error,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
            },
            confirmButton = {
                Button(
                    onClick = {
                        viewModel.startExport(passwordInput)
                        showExportPasswordDialog = false
                    },
                    enabled = passwordInput.length >= 6 && passwordInput == passwordConfirm,
                    shape = FieldShape,
                ) {
                    Text(stringResource(R.string.backupExportAction))
                }
            },
            dismissButton = {
                TextButton(onClick = { showExportPasswordDialog = false }) {
                    Text(stringResource(R.string.cancel))
                }
            },
        )
    }

    when (val state = uiState) {
        is BackupUiState.ImportPasswordRequired -> {
            var importPass by remember { mutableStateOf("") }
            AlertDialog(
                onDismissRequest = viewModel::resetState,
                title = { Text(stringResource(R.string.backupImportDecrypt)) },
                text = {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(stringResource(R.string.backupImportPasswordDesc))
                        OutlinedTextField(
                            value = importPass,
                            onValueChange = { importPass = it },
                            label = { Text(stringResource(R.string.backupPasswordPlaceholder)) },
                            visualTransformation = PasswordVisualTransformation(),
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth(),
                            shape = FieldShape,
                        )
                    }
                },
                confirmButton = {
                    Button(
                        onClick = { viewModel.decryptAndPreview(importPass) },
                        enabled = importPass.isNotBlank(),
                        shape = FieldShape,
                    ) {
                        Text(stringResource(R.string.backupImportDecrypt))
                    }
                },
                dismissButton = {
                    TextButton(onClick = viewModel::resetState) {
                        Text(stringResource(R.string.cancel))
                    }
                },
            )
        }
        is BackupUiState.ImportPreview -> {
            val configuration = LocalConfiguration.current
            val previewScroll = rememberScrollState()
            val previewKnownTypes =
                remember(state.previewInfo.envelope.services) {
                    state.previewInfo.envelope.services
                        .mapNotNull { BackupServiceTypeMapper.serviceType(it.type) }
                        .toSet()
                }
            val previewHomeTypeSet =
                remember(previewKnownTypes) {
                    previewKnownTypes.filter { it.isHomeService }.toSet()
                }
            val previewArrTypeSet =
                remember(previewKnownTypes) {
                    previewKnownTypes.filter { it.isArrStack }.toSet()
                }
            val selectedImportInstanceCount =
                remember(state.previewInfo.envelope.services, selectedImportTypes) {
                    state.previewInfo.envelope.services.count { entry ->
                        BackupServiceTypeMapper.serviceType(entry.type)?.let { selectedImportTypes.contains(it) } == true
                    }
                }

            Dialog(onDismissRequest = viewModel::resetState) {
                PanelCard(
                    modifier =
                        Modifier
                            .padding(16.dp)
                            .heightIn(max = configuration.screenHeightDp.dp * 0.82f),
                ) {
                    Column(
                        modifier =
                            Modifier
                                .fillMaxWidth()
                                .padding(24.dp),
                        verticalArrangement = Arrangement.spacedBy(16.dp),
                    ) {
                        Column(
                            modifier =
                                Modifier
                                    .weight(1f)
                                    .verticalScroll(previewScroll),
                            verticalArrangement = Arrangement.spacedBy(16.dp),
                        ) {
                            Text(
                                text = stringResource(R.string.backupImportPreviewTitle),
                                style = MaterialTheme.typography.titleLarge,
                            )
                            val totalStr = stringResource(R.string.backupPreviewServices, state.previewInfo.totalFound)
                            Text(totalStr)

                            if (state.previewInfo.unknownCount > 0) {
                                val unknownStr = stringResource(R.string.backupPreviewUnknown, state.previewInfo.unknownCount)
                                Notice(StatusTone.Warning, unknownStr)
                            }

                            Text(
                                text = stringResource(R.string.backupSelectionTitle),
                                style = MaterialTheme.typography.titleSmall,
                            )
                            Text(
                                text = stringResource(R.string.backupSelectionSubtitle),
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )

                            FlowRow(
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                BackupSelectionChip(
                                    label = stringResource(R.string.backupSelectionAll),
                                    selected = previewKnownTypes.isNotEmpty() && selectedImportTypes.containsAll(previewKnownTypes),
                                    onClick = { viewModel.toggleAllImportTypes() },
                                )
                                BackupSelectionChip(
                                    label = stringResource(R.string.backupSelectionHome),
                                    selected = previewHomeTypeSet.isNotEmpty() && selectedImportTypes.containsAll(previewHomeTypeSet),
                                    enabled = previewHomeTypeSet.isNotEmpty(),
                                    onClick = { viewModel.toggleHomeImportTypes() },
                                )
                                BackupSelectionChip(
                                    label = stringResource(R.string.backupSelectionArr),
                                    selected = previewArrTypeSet.isNotEmpty() && selectedImportTypes.containsAll(previewArrTypeSet),
                                    enabled = previewArrTypeSet.isNotEmpty(),
                                    onClick = { viewModel.toggleArrImportTypes() },
                                )
                            }

                            FlowRow(
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                ServiceType.homeTypes.plus(ServiceType.arrStackTypes).distinct().forEach { type ->
                                    if (previewKnownTypes.contains(type)) {
                                        BackupSelectionChip(
                                            label = backupServiceDisplayName(type),
                                            selected = selectedImportTypes.contains(type),
                                            onClick = { viewModel.toggleImportType(type) },
                                        )
                                    }
                                }
                            }

                            Text(
                                text = stringResource(R.string.backupSelectionSelectedCount, selectedImportInstanceCount),
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )

                            Notice(StatusTone.Error, stringResource(R.string.backupPreviewWarning))
                        }

                        Row(
                            horizontalArrangement = Arrangement.End,
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            TextButton(onClick = viewModel::resetState) {
                                Text(stringResource(R.string.cancel))
                            }
                            Spacer(Modifier.width(8.dp))
                            Button(
                                onClick = viewModel::applyImport,
                                enabled = selectedImportTypes.isNotEmpty(),
                                colors = ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.error),
                                shape = FieldShape,
                            ) {
                                Text(stringResource(R.string.backupImportApply))
                            }
                        }
                    }
                }
            }
        }
        is BackupUiState.Exporting, is BackupUiState.ImportDecrypting, is BackupUiState.ImportApplying -> {
            Dialog(onDismissRequest = {}) {
                PanelCard {
                    Column(
                        modifier = Modifier.padding(32.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(16.dp),
                    ) {
                        CircularProgressIndicator()
                        Text(
                            text =
                                when (uiState) {
                                    is BackupUiState.Exporting -> stringResource(R.string.backupExporting)
                                    is BackupUiState.ImportApplying -> stringResource(R.string.backupApplying)
                                    else -> stringResource(R.string.backupDecrypting)
                                },
                            style = MaterialTheme.typography.bodyMedium,
                        )
                    }
                }
            }
        }
        is BackupUiState.ImportSuccess -> {
            LaunchedEffect(Unit) {
                delay(2500)
                viewModel.resetState()
            }
            AlertDialog(
                onDismissRequest = viewModel::resetState,
                title = { Text(stringResource(R.string.backupImportTitle)) },
                text = { Text(stringResource(R.string.backupImportSuccess)) },
                confirmButton = {
                    Button(onClick = viewModel::resetState, shape = FieldShape) {
                        Text(stringResource(R.string.confirm))
                    }
                },
            )
        }
        is BackupUiState.Error -> {
            AlertDialog(
                onDismissRequest = viewModel::dismissError,
                title = { Text(stringResource(R.string.error)) },
                text = { Text(state.message) },
                confirmButton = {
                    Button(onClick = viewModel::dismissError, shape = FieldShape) {
                        Text(stringResource(R.string.confirm))
                    }
                },
            )
        }
        else -> {}
    }
}

@Composable
private fun BackupSelectionChip(
    label: String,
    selected: Boolean,
    onClick: () -> Unit,
    enabled: Boolean = true,
) {
    FilterChip(
        selected = selected,
        onClick = onClick,
        enabled = enabled,
        label = { Text(label, maxLines = 1, overflow = TextOverflow.Ellipsis) },
    )
}

@Composable
private fun backupServiceDisplayName(type: ServiceType): String =
    when (type) {
        ServiceType.PORTAINER -> stringResource(R.string.service_portainer)
        ServiceType.PIHOLE -> stringResource(R.string.service_pihole)
        ServiceType.ADGUARD_HOME -> stringResource(R.string.service_adguard_home)
        ServiceType.TECHNITIUM -> stringResource(R.string.service_technitium)
        ServiceType.BESZEL -> stringResource(R.string.service_beszel)
        ServiceType.HEALTHCHECKS -> stringResource(R.string.service_healthchecks)
        ServiceType.LINUX_UPDATE -> stringResource(R.string.service_linux_update)
        ServiceType.DOCKHAND -> stringResource(R.string.service_dockhand)
        ServiceType.DOCKMON -> stringResource(R.string.service_dockmon)
        ServiceType.KOMODO -> stringResource(R.string.service_komodo)
        ServiceType.MALTRAIL -> stringResource(R.string.service_maltrail)
        ServiceType.UPTIME_KUMA -> stringResource(R.string.service_uptime_kuma)
        ServiceType.UNIFI_NETWORK -> stringResource(R.string.service_unifi_network)
        ServiceType.CRAFTY_CONTROLLER -> stringResource(R.string.service_crafty_controller)
        ServiceType.GITEA -> stringResource(R.string.service_gitea)
        ServiceType.NGINX_PROXY_MANAGER -> stringResource(R.string.service_nginx_proxy_manager)
        ServiceType.PANGOLIN -> stringResource(R.string.service_pangolin)
        ServiceType.PATCHMON -> stringResource(R.string.service_patchmon)
        ServiceType.JELLYSTAT -> stringResource(R.string.service_jellystat)
        ServiceType.PLEX -> stringResource(R.string.service_plex)
        ServiceType.RADARR -> stringResource(R.string.service_radarr)
        ServiceType.SONARR -> stringResource(R.string.service_sonarr)
        ServiceType.LIDARR -> stringResource(R.string.service_lidarr)
        ServiceType.QBITTORRENT -> stringResource(R.string.service_qbittorrent)
        ServiceType.JELLYSEERR -> stringResource(R.string.service_jellyseerr)
        ServiceType.PROWLARR -> stringResource(R.string.service_prowlarr)
        ServiceType.BAZARR -> stringResource(R.string.service_bazarr)
        ServiceType.GLUETUN -> stringResource(R.string.service_gluetun)
        ServiceType.FLARESOLVERR -> stringResource(R.string.service_flaresolverr)
        ServiceType.WAKAPI -> stringResource(R.string.service_wakapi)
        ServiceType.PROXMOX -> stringResource(R.string.service_proxmox)
        ServiceType.TRUENAS -> stringResource(R.string.service_truenas)
        ServiceType.HOME_ASSISTANT -> stringResource(R.string.service_home_assistant)
        ServiceType.IMMICH -> stringResource(R.string.service_immich)
        ServiceType.NAVIDROME -> stringResource(R.string.service_navidrome)
        ServiceType.MINIFLUX -> stringResource(R.string.service_miniflux)
        ServiceType.CHANGEDETECTION -> stringResource(R.string.service_changedetection)
        ServiceType.VIKUNJA -> stringResource(R.string.service_vikunja)
        ServiceType.LINKDING -> stringResource(R.string.service_linkding)
        ServiceType.GOTIFY -> stringResource(R.string.service_gotify)
        ServiceType.MEALIE -> stringResource(R.string.service_mealie)
        ServiceType.AUDIOBOOKSHELF -> stringResource(R.string.service_audiobookshelf)
        ServiceType.PAPERLESS -> stringResource(R.string.service_paperless)
        ServiceType.JELLYFIN -> stringResource(R.string.service_jellyfin)
        ServiceType.UNRAID -> stringResource(R.string.service_unraid)
        ServiceType.PTERODACTYL -> stringResource(R.string.service_pterodactyl)
        ServiceType.CALAGOPUS -> stringResource(R.string.service_calagopus)
        ServiceType.UNKNOWN -> type.displayName
    }
