package com.homelab.app.ui.common

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CloudOff
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.WifiOff
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.homelab.app.R
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor

@Composable
fun ErrorScreen(
    message: String,
    onRetry: () -> Unit,
    isOffline: Boolean = false,
    modifier: Modifier = Modifier,
) {
    // No network is a condition of the phone, not a fault of the server: it gets the warning tone.
    val tone = if (isOffline) StatusTone.Warning else StatusTone.Error
    val title = stringResource(if (isOffline) R.string.error_network else R.string.error_service_unavailable)
    StateMessage(
        icon = if (isOffline) Icons.Default.WifiOff else Icons.Default.CloudOff,
        title = title,
        message = message.takeIf { it != title },
        tint = tone.color,
        iconContainer = tone.containerColor,
        modifier = modifier,
    ) {
        Button(
            onClick = onRetry,
            shape = FieldShape,
            modifier = Modifier.heightIn(min = 48.dp),
            contentPadding = PaddingValues(horizontal = Spacing.xxl, vertical = Spacing.m),
        ) {
            Icon(Icons.Default.Refresh, contentDescription = null, modifier = Modifier.padding(end = Spacing.s).size(18.dp))
            Text(stringResource(R.string.retry))
        }
    }
}
