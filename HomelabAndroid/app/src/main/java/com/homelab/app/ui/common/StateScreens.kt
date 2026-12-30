package com.homelab.app.ui.common

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.homelab.app.R
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.ChipShape
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.Spacing

/** Icon, title, explanation, one action. Shared by the empty, error and offline states. */
@Composable
fun StateMessage(
    icon: ImageVector,
    title: String,
    modifier: Modifier = Modifier,
    message: String? = null,
    tint: Color = MaterialTheme.colorScheme.onSurfaceVariant,
    iconContainer: Color = MaterialTheme.colorScheme.surfaceContainerHigh,
    action: @Composable (() -> Unit)? = null,
) {
    BoxWithConstraints(modifier = modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        // Long messages scroll, unless the caller already sits inside a scrolling parent.
        val scroll = if (constraints.hasBoundedHeight) Modifier.verticalScroll(rememberScrollState()) else Modifier
        Column(
            modifier =
                Modifier
                    .widthIn(max = 420.dp)
                    .then(scroll)
                    .padding(Spacing.xxl),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(Spacing.s),
        ) {
            Surface(
                shape = CircleShape,
                color = iconContainer,
                modifier = Modifier.padding(bottom = Spacing.s).size(72.dp),
            ) {
                Box(contentAlignment = Alignment.Center) {
                    Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(32.dp))
                }
            }
            Text(
                text = title,
                style = MaterialTheme.typography.titleLarge,
                color = MaterialTheme.colorScheme.onSurface,
                textAlign = TextAlign.Center,
            )
            if (!message.isNullOrBlank()) {
                Text(
                    text = message,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    textAlign = TextAlign.Center,
                )
            }
            if (action != null) {
                Box(modifier = Modifier.padding(top = Spacing.l)) { action() }
            }
        }
    }
}

/** First load of a dashboard: the outline of the panels that are about to appear. */
@Composable
fun LoadingScreen(modifier: Modifier = Modifier) {
    val transition = rememberInfiniteTransition(label = "loading")
    val alpha =
        transition.animateFloat(
            initialValue = 1f,
            targetValue = 0.55f,
            animationSpec = infiniteRepeatable(tween(900, easing = LinearEasing), RepeatMode.Reverse),
            label = "loading_alpha",
        )
    val label = stringResource(R.string.loading)
    Column(
        modifier =
            modifier
                .fillMaxSize()
                .clearAndSetSemantics {
                    contentDescription = label
                    liveRegion = LiveRegionMode.Polite
                }
                // Read in the layer block: the pulse redraws a layer, it never recomposes.
                .graphicsLayer { this.alpha = alpha.value }
                .padding(Spacing.l),
        verticalArrangement = Arrangement.spacedBy(Spacing.m),
    ) {
        PlaceholderPanel(barWidths = listOf(0.35f, 0.7f, 0.5f))
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.m)) {
            PlaceholderPanel(barWidths = listOf(0.5f, 0.8f), modifier = Modifier.weight(1f))
            PlaceholderPanel(barWidths = listOf(0.5f, 0.8f), modifier = Modifier.weight(1f))
        }
        PlaceholderPanel(barWidths = listOf(0.3f, 0.9f, 0.9f, 0.6f))
    }
}

@Composable
private fun PlaceholderPanel(
    barWidths: List<Float>,
    modifier: Modifier = Modifier,
) {
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier = modifier.fillMaxWidth(),
    ) {
        Column(modifier = Modifier.padding(Spacing.l), verticalArrangement = Arrangement.spacedBy(Spacing.m)) {
            barWidths.forEachIndexed { index, width ->
                PlaceholderBar(Modifier.fillMaxWidth(width), height = if (index == 1) 24.dp else 12.dp)
            }
        }
    }
}

/** Stands in for a line of text that is still loading. */
@Composable
fun PlaceholderBar(
    modifier: Modifier = Modifier,
    height: Dp = 12.dp,
) {
    Surface(
        shape = ChipShape,
        color = MaterialTheme.colorScheme.surfaceContainerHigh,
        modifier = modifier.height(height),
    ) {}
}
