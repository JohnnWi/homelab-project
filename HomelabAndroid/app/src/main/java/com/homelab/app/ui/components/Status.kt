package com.homelab.app.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.PriorityHigh
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.homelab.app.ui.theme.ChipShape
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.components.Notice
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.StatusDot
import com.homelab.app.ui.components.StatusMark
import com.homelab.app.ui.components.Tag

/** Each tone has its own glyph: the meaning survives without colour vision. */
val StatusTone.icon: ImageVector
    get() = when (this) {
        StatusTone.Ok -> Icons.Default.Check
        StatusTone.Warning -> Icons.Default.PriorityHigh
        StatusTone.Error -> Icons.Default.Close
        StatusTone.Info -> Icons.Default.Info
        StatusTone.Unknown -> Icons.Default.Remove
    }

@Composable
fun StatusBadge(tone: StatusTone, label: String, modifier: Modifier = Modifier) {
    Surface(shape = ChipShape, color = tone.containerColor, contentColor = tone.color, modifier = modifier) {
        Row(
            modifier = Modifier.padding(horizontal = Spacing.s, vertical = Spacing.xs),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.xs)
        ) {
            Icon(tone.icon, contentDescription = null, modifier = Modifier.size(12.dp))
            Text(
                text = label,
                style = MaterialTheme.typography.labelSmall,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

/** Compact mark for the expected state. [label] is read by TalkBack. */
@Composable
fun StatusDot(tone: StatusTone, modifier: Modifier = Modifier, label: String? = null, size: Dp = 8.dp) {
    Box(
        modifier = modifier
            .then(if (label != null) Modifier.semantics { contentDescription = label } else Modifier)
            .size(size)
            .background(tone.color, CircleShape)
    )
}

/** Trailing mark of a row: a dot for the expected state, glyph and words for anything else. */
@Composable
fun StatusMark(tone: StatusTone, label: String, modifier: Modifier = Modifier) {
    if (tone == StatusTone.Ok) StatusDot(tone, modifier, label) else StatusBadge(tone, label, modifier)
}

/** Message inside a page: something failed, is partial, or needs attention. */
@Composable
fun Notice(tone: StatusTone, text: String, modifier: Modifier = Modifier, action: @Composable (() -> Unit)? = null) {
    Surface(color = tone.containerColor, shape = TileShape, modifier = modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier.padding(Spacing.m),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.m)
        ) {
            Icon(tone.icon, contentDescription = null, tint = tone.color, modifier = Modifier.size(20.dp))
            Text(
                text = text,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurface,
                modifier = Modifier.weight(1f)
            )
            action?.invoke()
        }
    }
}

/** Short neutral or coloured label: type, version, tag. States use [StatusBadge]. */
@Composable
fun Tag(label: String, modifier: Modifier = Modifier, color: Color = MaterialTheme.colorScheme.onSurfaceVariant) {
    Surface(shape = ChipShape, color = color.copy(alpha = 0.12f), contentColor = color, modifier = modifier) {
        Text(
            text = label,
            style = MaterialTheme.typography.labelSmall,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(horizontal = Spacing.s, vertical = Spacing.xs)
        )
    }
}
