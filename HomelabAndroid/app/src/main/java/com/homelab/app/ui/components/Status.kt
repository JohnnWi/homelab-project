package com.homelab.app.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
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
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.homelab.app.ui.theme.ChipShape
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor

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
