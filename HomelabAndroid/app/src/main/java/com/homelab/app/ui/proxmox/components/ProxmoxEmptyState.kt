package com.homelab.app.ui.proxmox.components

import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import com.homelab.app.ui.common.StateMessage
import com.homelab.app.ui.theme.StatusGray

@Composable
fun ProxmoxEmptyState(
    icon: ImageVector,
    title: String,
    subtitle: String? = null,
    iconTint: Color = StatusGray,
) {
    StateMessage(icon = icon, title = title, message = subtitle, tint = iconTint)
}
