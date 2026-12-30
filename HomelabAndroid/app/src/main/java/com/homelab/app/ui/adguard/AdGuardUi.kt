package com.homelab.app.ui.adguard

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ListAlt
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.homelab.app.R
import com.homelab.app.ui.common.StateMessage
import com.homelab.app.ui.components.SectionHeader
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color

@Composable
fun AdGuardGlassCard(
    modifier: Modifier = Modifier,
    shape: Shape = FieldShape,
    content: @Composable () -> Unit,
) {
    Surface(
        modifier = modifier,
        shape = shape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
    ) {
        Box(modifier = Modifier.fillMaxWidth()) { content() }
    }
}

@Composable
fun AdGuardSectionHeader(title: String) = SectionHeader(title)

@Composable
fun AdGuardEmptyState(
    text: String,
    modifier: Modifier = Modifier,
) {
    StateMessage(icon = Icons.AutoMirrored.Filled.ListAlt, title = text, modifier = modifier)
}

@Composable
fun AdGuardDeleteBackground(
    modifier: Modifier = Modifier,
    isActive: Boolean,
    shape: Shape = FieldShape,
) {
    Box(
        modifier =
            modifier
                .fillMaxWidth()
                .clip(shape)
                .background(
                    if (isActive) {
                        MaterialTheme.colorScheme.error.copy(alpha = 0.9f)
                    } else {
                        Color.Transparent
                    },
                ).padding(end = 18.dp),
        contentAlignment = Alignment.CenterEnd,
    ) {
        if (isActive) {
            Surface(
                shape = TileShape,
                color = MaterialTheme.colorScheme.onError.copy(alpha = 0.12f),
            ) {
                androidx.compose.material3.Icon(
                    Icons.Default.Delete,
                    contentDescription = stringResource(R.string.delete),
                    tint = MaterialTheme.colorScheme.onError,
                    modifier = Modifier.size(20.dp).padding(10.dp),
                )
            }
        }
    }
}
