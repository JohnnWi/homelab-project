package com.homelab.app.ui.components

import android.annotation.SuppressLint
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import coil3.compose.SubcomposeAsyncImage
import com.homelab.app.ui.theme.backgroundColor
import com.homelab.app.ui.theme.fallbackIcon
import com.homelab.app.ui.theme.iconCandidatesFor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ServiceType

@Composable
@SuppressLint("DiscouragedApi", "LocalContextResourcesRead", "ModifierParameter")
fun ServiceIcon(
    type: ServiceType,
    size: Dp = 56.dp,
    iconSize: Dp = size * 0.65f,
    cornerRadius: Dp = 12.dp,
    modifier: Modifier = Modifier,
    content: @Composable (() -> Unit)? = null,
) {
    val dark = isThemeDark()
    val candidatesKey = remember(type, dark) { type.iconCandidatesFor(dark).joinToString(separator = "|") }
    val iconSources = remember(type, candidatesKey) { type.iconCandidatesFor(dark) }
    var sourceIndex by remember(type, candidatesKey) { mutableIntStateOf(0) }
    val currentSource = iconSources.getOrNull(sourceIndex)
    val context = LocalContext.current
    val localServiceIcon =
        remember(type) {
            if (type == ServiceType.HOME_ASSISTANT) {
                com.homelab.app.R.drawable.service_home_assistant
            } else if (type == ServiceType.IMMICH) {
                com.homelab.app.R.drawable.service_immich
            } else if (type == ServiceType.NAVIDROME) {
                com.homelab.app.R.drawable.service_navidrome
            } else if (type == ServiceType.MINIFLUX) {
                com.homelab.app.R.drawable.service_miniflux
            } else if (type == ServiceType.CHANGEDETECTION) {
                com.homelab.app.R.drawable.service_changedetection
            } else if (type == ServiceType.VIKUNJA) {
                com.homelab.app.R.drawable.service_vikunja
            } else if (type == ServiceType.LINKDING) {
                com.homelab.app.R.drawable.service_linkding
            } else if (type == ServiceType.GOTIFY) {
                com.homelab.app.R.drawable.service_gotify
            } else if (type == ServiceType.MEALIE) {
                com.homelab.app.R.drawable.service_mealie
            } else if (type == ServiceType.AUDIOBOOKSHELF) {
                com.homelab.app.R.drawable.service_audiobookshelf
            } else if (type == ServiceType.PAPERLESS) {
                com.homelab.app.R.drawable.service_paperless_ngx
            } else if (type == ServiceType.JELLYFIN) {
                com.homelab.app.R.drawable.service_jellyfin
            } else if (type == ServiceType.UNRAID) {
                com.homelab.app.R.drawable.service_unraid
            } else if (type == ServiceType.UNIFI_NETWORK) {
                context.resources.getIdentifier("service_unifi", "drawable", context.packageName)
            } else {
                0
            }
        }

    Surface(
        shape = RoundedCornerShape(cornerRadius),
        color = type.backgroundColor,
        modifier = modifier.size(size),
    ) {
        Box(contentAlignment = Alignment.Center) {
            if (content != null) {
                content()
            } else {
                val fallback: @Composable () -> Unit = {
                    Icon(
                        imageVector = type.fallbackIcon,
                        contentDescription = type.displayName,
                        tint = type.primaryColor,
                        modifier = Modifier.size(iconSize * 0.72f),
                    )
                }

                if (localServiceIcon != 0) {
                    Image(
                        painter = painterResource(localServiceIcon),
                        contentDescription = type.displayName,
                        modifier = Modifier.size(iconSize),
                        contentScale = ContentScale.Fit,
                    )
                } else if (currentSource != null) {
                    SubcomposeAsyncImage(
                        model = currentSource,
                        contentDescription = type.displayName,
                        modifier = Modifier.size(iconSize),
                        contentScale = ContentScale.Fit,
                        loading = { fallback() },
                        error = {
                            if (sourceIndex < iconSources.lastIndex) {
                                LaunchedEffect(sourceIndex) {
                                    sourceIndex += 1
                                }
                            }
                            fallback()
                        },
                    )
                } else {
                    fallback()
                }
            }
        }
    }
}
