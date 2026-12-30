package com.homelab.app.ui.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.SystemUpdate
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.homelab.app.R
import com.homelab.app.ui.components.IconTile
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color

@Composable
fun UpdatePopupDialog(
    version: String,
    changelog: String?,
    updateUrl: String,
    onUpdate: () -> Unit,
    onDismiss: () -> Unit,
) {
    val uriHandler = LocalUriHandler.current

    Dialog(
        onDismissRequest = onDismiss,
        properties =
            DialogProperties(
                usePlatformDefaultWidth = false,
            ),
    ) {
        Surface(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp),
            shape = PanelShape,
            color = MaterialTheme.colorScheme.surfaceContainerLow,
            border = panelBorder(),
        ) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                // Colored header section
                Box(
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    // Header background
                    Surface(
                        modifier = Modifier.fillMaxWidth(),
                        color = Color.Transparent,
                    ) {
                        Column(
                            modifier =
                                Modifier
                                    .fillMaxWidth()
                                    .padding(top = 36.dp, bottom = 24.dp, start = 24.dp, end = 24.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            // Icon
                            IconTile(Icons.Default.SystemUpdate, tint = MaterialTheme.colorScheme.primary, size = 56.dp)

                            // Title
                            Text(
                                text = stringResource(R.string.update_popup_title),
                                style = MaterialTheme.typography.headlineSmall,
                                textAlign = TextAlign.Center,
                            )

                            // Version badge
                            Tag("v$version", color = MaterialTheme.colorScheme.primary)
                        }
                    }

                    // Close button top-right
                    IconButton(
                        onClick = onDismiss,
                        modifier =
                            Modifier
                                .align(Alignment.TopEnd)
                                .padding(top = 8.dp, end = 8.dp)
                                .size(36.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Default.Close,
                            contentDescription = stringResource(R.string.close),
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }

                HorizontalDivider(
                    modifier = Modifier.padding(horizontal = 16.dp),
                    color = MaterialTheme.colorScheme.outlineVariant,
                )

                // Changelog or generic message
                if (!changelog.isNullOrBlank()) {
                    Surface(
                        shape = TileShape,
                        color = MaterialTheme.colorScheme.surfaceContainer,
                        border = panelBorder(),
                        modifier =
                            Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 16.dp)
                                .padding(top = 16.dp)
                                .heightIn(min = 180.dp, max = 380.dp),
                    ) {
                        Text(
                            text = changelog,
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier =
                                Modifier
                                    .verticalScroll(rememberScrollState())
                                    .padding(16.dp),
                        )
                    }
                } else {
                    Text(
                        text = stringResource(R.string.update_popup_body),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center,
                        modifier =
                            Modifier
                                .padding(horizontal = 24.dp)
                                .padding(top = 16.dp),
                    )
                }

                Spacer(modifier = Modifier.height(20.dp))

                // Update button
                Button(
                    onClick = {
                        uriHandler.openUri(updateUrl)
                        onUpdate()
                    },
                    modifier =
                        Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp)
                            .heightIn(min = 48.dp),
                    shape = FieldShape,
                ) {
                    Text(
                        text = stringResource(R.string.settings_update_action),
                        style = MaterialTheme.typography.labelLarge,
                    )
                }

                Spacer(modifier = Modifier.height(20.dp))
            }
        }
    }
}
