package com.homelab.app.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.contentColorFor
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.takeOrElse
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.components.ActionTile
import com.homelab.app.ui.components.CodeBlock
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.IconTile
import com.homelab.app.ui.components.KeyValueRow
import com.homelab.app.ui.components.MetricGrid
import com.homelab.app.ui.components.MetricTile
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.PanelNote
import com.homelab.app.ui.components.PanelRow
import com.homelab.app.ui.components.PanelRows
import com.homelab.app.ui.components.SectionHeader
import com.homelab.app.ui.components.TileCard
import com.homelab.app.ui.components.panelBorder
import androidx.compose.ui.draw.alpha
import androidx.compose.foundation.lazy.items

/** Hairline used by every panel: it separates surfaces without shadows. */
@Composable
fun panelBorder(color: Color = MaterialTheme.colorScheme.outlineVariant): BorderStroke = BorderStroke(1.dp, color)

/** The main container of a screen: optional header (icon, title, trailing), then content. */
@Composable
fun HomelabPanel(
    modifier: Modifier = Modifier,
    title: String? = null,
    icon: ImageVector? = null,
    accent: Color = MaterialTheme.colorScheme.primary,
    trailing: @Composable (() -> Unit)? = null,
    contentSpacing: Dp = Spacing.s,
    content: @Composable ColumnScope.() -> Unit
) {
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        contentColor = MaterialTheme.colorScheme.onSurface,
        border = panelBorder(),
        modifier = modifier.fillMaxWidth()
    ) {
        Column(modifier = Modifier.padding(Spacing.l)) {
            if (title != null) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(Spacing.s),
                    modifier = Modifier.fillMaxWidth().padding(bottom = Spacing.m)
                ) {
                    if (icon != null) {
                        Icon(icon, contentDescription = null, tint = accent, modifier = Modifier.size(20.dp))
                    }
                    Text(
                        text = title,
                        style = MaterialTheme.typography.titleMedium,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f).semantics { heading() }
                    )
                    trailing?.invoke()
                }
            }
            Column(verticalArrangement = Arrangement.spacedBy(contentSpacing), content = content)
        }
    }
}

/** Title of a group of panels or rows, with an optional [count] or trailing item. */
@Composable
fun SectionHeader(
    title: String,
    modifier: Modifier = Modifier,
    count: String? = null,
    trailing: @Composable (() -> Unit)? = null
) {
    Row(
        modifier = modifier.fillMaxWidth().padding(start = Spacing.xs, top = Spacing.s),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = title,
            style = MaterialTheme.typography.titleSmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.weight(1f).semantics { heading() }
        )
        if (count != null) {
            Text(count, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        trailing?.invoke()
    }
}

/**
 * One figure: the value leads in the text colour, the label explains it, colour stays on the icon.
 * A tile that filters the list below it shows its state with [selected].
 */
@Composable
fun MetricTile(
    label: String,
    value: String,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    tint: Color = MaterialTheme.colorScheme.primary,
    selected: Boolean = false,
    onClick: (() -> Unit)? = null
) {
    val outline = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant
    TileCard(modifier = modifier, onClick = onClick, border = panelBorder(outline)) {
        Column(modifier = Modifier.padding(Spacing.m)) {
            if (icon != null) {
                Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.padding(bottom = Spacing.s).size(20.dp))
            }
            // The slot keeps its height when a long figure shrinks, so tiles in a row stay aligned.
            Box(
                contentAlignment = Alignment.BottomStart,
                modifier = Modifier.heightIn(min = with(LocalDensity.current) { 28.sp.toDp() })
            ) {
                Text(
                    text = value,
                    style = MaterialTheme.typography.headlineSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    autoSize = TextAutoSize.StepBased(minFontSize = 14.sp, maxFontSize = 22.sp)
                )
            }
            Text(
                text = label,
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

/** Metrics on a grid of [columns]; the last row keeps the same column width. */
@Composable
fun MetricGrid(metrics: List<Pair<String, String>>, columns: Int = 3, modifier: Modifier = Modifier) {
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(Spacing.s)) {
        metrics.chunked(columns).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s)) {
                row.forEach { (label, value) -> MetricTile(label, value, Modifier.weight(1f)) }
                repeat(columns - row.size) { Box(Modifier.weight(1f)) }
            }
        }
    }
}

/** Label on the left, value on the right. The value wraps instead of being cut. */
@Composable
fun KeyValueRow(label: String, value: String, modifier: Modifier = Modifier) {
    Row(
        modifier = modifier.fillMaxWidth().padding(vertical = Spacing.xs),
        horizontalArrangement = Arrangement.spacedBy(Spacing.l)
    ) {
        Text(label, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(
            text = value,
            style = MaterialTheme.typography.labelLarge,
            textAlign = TextAlign.End,
            modifier = Modifier.weight(1f)
        )
    }
}

/** List row: leading mark, title and detail, trailing value or badge. At least 48dp tall. */
@Composable
fun PanelRow(
    title: String,
    modifier: Modifier = Modifier,
    detail: String? = null,
    detailLines: Int = 2,
    leading: @Composable (() -> Unit)? = null,
    trailing: @Composable (() -> Unit)? = null
) {
    Row(
        modifier = modifier.fillMaxWidth().heightIn(min = 48.dp).padding(vertical = Spacing.xs),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Spacing.m)
    ) {
        leading?.invoke()
        Column(modifier = Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (!detail.isNullOrBlank()) {
                Text(
                    text = detail,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = detailLines,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
        trailing?.invoke()
    }
}

/** Rows of a panel separated by hairlines. */
@Composable
fun <T> PanelRows(items: List<T>, row: @Composable (T) -> Unit) {
    Column {
        items.forEachIndexed { index, item ->
            if (index > 0) HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
            row(item)
        }
    }
}

/** Secondary line inside a panel: nothing to show, no permission, a section that failed. */
@Composable
fun PanelNote(text: String, modifier: Modifier = Modifier) {
    Text(
        text = text,
        style = MaterialTheme.typography.bodyMedium,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = modifier
    )
}

/** Label of a "Label: value" string resource, for layouts that place the two parts separately. */
@Composable
fun labelOf(resId: Int): String = stringResource(resId, "").trim().trimEnd(':', '\u00A0', '\u202F', ' ')

/** Panel without a header, for entries of a list. Pass [color] only when the whole panel carries a status. */
@Composable
fun PanelCard(
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    color: Color = MaterialTheme.colorScheme.surfaceContainerLow,
    border: BorderStroke? = panelBorder(),
    content: @Composable ColumnScope.() -> Unit
) = FlatCard(PanelShape, modifier, onClick, color, border, content)

/** Same as [PanelCard] one level down: groups content inside a panel. */
@Composable
fun TileCard(
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    color: Color = MaterialTheme.colorScheme.surfaceContainer,
    border: BorderStroke? = panelBorder(),
    content: @Composable ColumnScope.() -> Unit
) = FlatCard(TileShape, modifier, onClick, color, border, content)

@Composable
private fun FlatCard(
    shape: Shape,
    modifier: Modifier,
    onClick: (() -> Unit)?,
    color: Color,
    border: BorderStroke?,
    content: @Composable ColumnScope.() -> Unit
) {
    val contentColor = MaterialTheme.colorScheme.contentColorFor(color).takeOrElse { MaterialTheme.colorScheme.onSurface }
    if (onClick != null) {
        Surface(onClick, modifier.fillMaxWidth(), shape = shape, color = color, contentColor = contentColor, border = border) {
            Column(content = content)
        }
    } else {
        Surface(modifier.fillMaxWidth(), shape = shape, color = color, contentColor = contentColor, border = border) {
            Column(content = content)
        }
    }
}

/** One action of a group: the icon carries the colour, the label stays readable. */
@Composable
fun ActionTile(
    icon: ImageVector,
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    tint: Color = MaterialTheme.colorScheme.primary,
    enabled: Boolean = true
) {
    Surface(
        onClick = onClick,
        enabled = enabled,
        shape = TileShape,
        color = MaterialTheme.colorScheme.surfaceContainer,
        contentColor = MaterialTheme.colorScheme.onSurface,
        border = panelBorder(),
        modifier = modifier.heightIn(min = 64.dp).alpha(if (enabled) 1f else 0.5f)
    ) {
        Column(
            modifier = Modifier.padding(horizontal = Spacing.s, vertical = Spacing.m),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(Spacing.xs, Alignment.CenterVertically)
        ) {
            Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(20.dp))
            Text(
                text = label,
                style = MaterialTheme.typography.labelMedium,
                textAlign = TextAlign.Center,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

/** Icon on a neutral tile, at the start of a row or a card: the colour stays on the symbol. */
@Composable
fun IconTile(
    icon: ImageVector,
    modifier: Modifier = Modifier,
    tint: Color = MaterialTheme.colorScheme.primary,
    size: Dp = 36.dp,
    contentDescription: String? = null
) {
    Surface(shape = TileShape, color = MaterialTheme.colorScheme.surfaceContainerHigh, modifier = modifier.size(size)) {
        Box(contentAlignment = Alignment.Center) {
            Icon(icon, contentDescription = contentDescription, tint = tint, modifier = Modifier.size(size * 0.55f))
        }
    }
}

/** Logs, configuration files, command output: monospace, selectable, on a neutral block. */
@Composable
fun CodeBlock(text: String, modifier: Modifier = Modifier) {
    Surface(
        shape = TileShape,
        color = MaterialTheme.colorScheme.surfaceContainerLowest,
        contentColor = MaterialTheme.colorScheme.onSurface,
        border = panelBorder(),
        modifier = modifier.fillMaxWidth()
    ) {
        SelectionContainer {
            Text(
                text = text,
                style = MaterialTheme.typography.bodySmall,
                fontFamily = FontFamily.Monospace,
                modifier = Modifier.padding(Spacing.m)
            )
        }
    }
}
