package com.homelab.app.ui.theme

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.Dns
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.Headphones
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Hub
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material.icons.filled.Movie
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.Restaurant
import androidx.compose.material.icons.filled.Router
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Security
import androidx.compose.material.icons.filled.Source
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material.icons.filled.Subtitles
import androidx.compose.material.icons.filled.Tv
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.VpnLock
import androidx.compose.material.icons.filled.Widgets
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.vector.ImageVector
import com.homelab.app.util.ServiceType

@Composable
@ReadOnlyComposable
fun isThemeDark(): Boolean = MaterialTheme.colorScheme.background.luminance() < 0.5f

/** Brand colours as published by each project; screens use [primaryColor]. */
private fun ServiceType.brandColor(dark: Boolean): Color =
    when (this) {
        ServiceType.PORTAINER -> Color(0xFF13B5EA)
        ServiceType.PIHOLE -> Color(0xFFCD2326)
        ServiceType.ADGUARD_HOME -> Color(0xFF34C759)
        ServiceType.TECHNITIUM -> Color(0xFF2D9CDB)
        ServiceType.PLEX -> Color(0xFFE5A00D)
        ServiceType.PROXMOX -> if (dark) Color(0xFFF59E0B) else Color(0xFFB45309)
        ServiceType.JELLYSTAT -> Color(0xFFC93DF6)
        ServiceType.BESZEL -> Color(0xFF8B5CF6)
        ServiceType.GITEA -> Color(0xFF609926)
        ServiceType.NGINX_PROXY_MANAGER -> Color(0xFFF15B2A)
        ServiceType.PANGOLIN -> Color(0xFFFF8A3D)
        ServiceType.HEALTHCHECKS -> Color(0xFF16A34A)
        ServiceType.LINUX_UPDATE -> Color(0xFF14B8A6)
        ServiceType.DOCKHAND -> Color(0xFF4A90A4)
        ServiceType.DOCKMON -> Color(0xFF0EA5E9)
        ServiceType.KOMODO -> if (dark) Color(0xFFF97316) else Color(0xFFC2410C)
        ServiceType.MALTRAIL -> Color(0xFFDC2626)
        ServiceType.UPTIME_KUMA -> if (dark) Color(0xFF22C55E) else Color(0xFF15803D)
        ServiceType.UNIFI_NETWORK -> Color(0xFF007AFF)
        ServiceType.CRAFTY_CONTROLLER -> Color(0xFF2E86FF)
        ServiceType.PATCHMON -> Color(0xFF0EA5E9)
        ServiceType.RADARR -> Color(0xFFFFC230)
        ServiceType.SONARR -> Color(0xFF89C5CF)
        ServiceType.LIDARR -> Color(0xFF006B3E)
        ServiceType.QBITTORRENT -> Color(0xFF2C86C1)
        ServiceType.JELLYSEERR -> Color(0xFF6C63FF)
        ServiceType.PROWLARR -> Color(0xFFF97316)
        ServiceType.BAZARR -> Color(0xFF2563EB)
        ServiceType.GLUETUN -> Color(0xFF06B6D4)
        ServiceType.FLARESOLVERR -> Color(0xFFFF4500)
        ServiceType.WAKAPI -> Color(0xFF2563EB)
        ServiceType.PTERODACTYL -> Color(0xFF5D87FF)
        ServiceType.CALAGOPUS -> Color(0xFF16A34A)
        ServiceType.TRUENAS -> if (dark) Color(0xFF0095D5) else Color(0xFF0078B0)
        ServiceType.HOME_ASSISTANT -> if (dark) Color(0xFF48C6F5) else Color(0xFF007BA6)
        ServiceType.IMMICH -> if (dark) Color(0xFFADCBFA) else Color(0xFF4250AF)
        ServiceType.NAVIDROME -> if (dark) Color(0xFFCE93D8) else Color(0xFF7B1FA2)
        ServiceType.MINIFLUX -> if (dark) Color(0xFFB0BEC5) else Color(0xFF37474F)
        ServiceType.CHANGEDETECTION -> if (dark) Color(0xFF94DBCC) else Color(0xFF006B60)
        ServiceType.VIKUNJA -> if (dark) Color(0xFF89D4FF) else Color(0xFF00669A)
        ServiceType.LINKDING -> if (dark) Color(0xFFB7ABFF) else Color(0xFF5641A7)
        ServiceType.GOTIFY -> if (dark) Color(0xFF8ACBFF) else Color(0xFF12649A)
        ServiceType.MEALIE -> if (dark) Color(0xFFFFB36B) else Color(0xFF994600)
        ServiceType.AUDIOBOOKSHELF -> if (dark) Color(0xFFFFC078) else Color(0xFF874704)
        ServiceType.PAPERLESS -> if (dark) Color(0xFF7BC47F) else Color(0xFF17541F)
        ServiceType.JELLYFIN -> if (dark) Color(0xFF00A4DC) else Color(0xFF00789F)
        ServiceType.UNRAID -> if (dark) Color(0xFFFF895A) else Color(0xFFBB420D)
        ServiceType.UNKNOWN -> if (dark) Color.LightGray else Color.Gray
    }

private const val MIN_ACCENT_CONTRAST = 4.5f

/** Moves a brand colour towards black or white just enough to be readable on a panel. */
private fun Color.readableOnPanel(dark: Boolean): Color {
    val panel = panelColor(dark).luminance()
    val target = if (dark) Color.White else Color.Black
    for (step in 0..20) {
        val candidate = lerp(this, target, step * 0.04f)
        val luminance = candidate.luminance()
        val contrast = (maxOf(luminance, panel) + 0.05f) / (minOf(luminance, panel) + 0.05f)
        if (contrast >= MIN_ACCENT_CONTRAST) return candidate
    }
    return target
}

private val lightAccents by lazy { ServiceType.entries.associateWith { it.brandColor(false).readableOnPanel(false) } }
private val darkAccents by lazy { ServiceType.entries.associateWith { it.brandColor(true).readableOnPanel(true) } }

/** Accent of the service: icons, meters, charts and short labels. Values stay on onSurface. */
val ServiceType.primaryColor: Color
    @Composable
    @ReadOnlyComposable
    get() = (if (isThemeDark()) darkAccents else lightAccents).getValue(this)

/** Tile behind the service icon. */
val ServiceType.backgroundColor: Color
    @Composable
    @ReadOnlyComposable
    get() {
        val dark = isThemeDark()
        return brandColor(dark).copy(alpha = if (dark) 0.16f else 0.10f)
    }

val ServiceType.iconUrl: String
    get() =
        when (this) {
            ServiceType.PORTAINER -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/portainer.png"
            ServiceType.PIHOLE -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/pi-hole.png"
            ServiceType.ADGUARD_HOME -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/adguard-home.png"
            ServiceType.TECHNITIUM -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/technitium.png"
            ServiceType.PROXMOX -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/proxmox.png"
            ServiceType.PLEX -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/plex.png"
            ServiceType.JELLYSTAT -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/jellystat.png"
            ServiceType.BESZEL -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/beszel.png"
            ServiceType.GITEA -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/gitea.png"
            ServiceType.NGINX_PROXY_MANAGER -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/nginx-proxy-manager.png"
            ServiceType.PANGOLIN -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/pangolin.png"
            ServiceType.HEALTHCHECKS -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/healthchecks.png"
            ServiceType.LINUX_UPDATE -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/linux-update-dashboard.png"
            ServiceType.DOCKHAND -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/dockhand.png"
            ServiceType.DOCKMON -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/dockmon.png"
            ServiceType.KOMODO -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/komodo.png"
            ServiceType.MALTRAIL -> "https://raw.githubusercontent.com/stamparm/maltrail/master/html/images/mlogo.png"
            ServiceType.UPTIME_KUMA -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/uptime-kuma.png"
            ServiceType.UNIFI_NETWORK -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/ubiquiti-unifi.png"
            ServiceType.CRAFTY_CONTROLLER -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/crafty-controller.png"
            ServiceType.PATCHMON -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/patchmon.png"
            ServiceType.RADARR -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/radarr.png"
            ServiceType.SONARR -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/sonarr.png"
            ServiceType.LIDARR -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/lidarr.png"
            ServiceType.QBITTORRENT -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/qbittorrent.png"
            ServiceType.JELLYSEERR -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/jellyseerr.png"
            ServiceType.PROWLARR -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/prowlarr.png"
            ServiceType.BAZARR -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/bazarr.png"
            ServiceType.GLUETUN -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/gluetun.png"
            ServiceType.FLARESOLVERR -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/flaresolverr.png"
            ServiceType.WAKAPI -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/wakapi.png"
            ServiceType.PTERODACTYL -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/pterodactyl.png"
            ServiceType.CALAGOPUS -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/calagopus.png"
            ServiceType.TRUENAS -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/truenas-scale.png"
            ServiceType.HOME_ASSISTANT -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/home-assistant.png"
            ServiceType.IMMICH -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/immich.png"
            ServiceType.NAVIDROME -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/navidrome.png"
            ServiceType.MINIFLUX -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/miniflux.png"
            ServiceType.CHANGEDETECTION -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/changedetection.png"
            ServiceType.VIKUNJA -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/vikunja.png"
            ServiceType.LINKDING -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/linkding.png"
            ServiceType.GOTIFY -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/gotify.png"
            ServiceType.MEALIE -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/mealie.png"
            ServiceType.AUDIOBOOKSHELF -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/audiobookshelf.png"
            ServiceType.PAPERLESS -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/paperless-ngx.png"
            ServiceType.JELLYFIN -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/jellyfin.png"
            ServiceType.UNRAID -> "https://cdn.jsdelivr.net/gh/selfhst/icons/png/unraid.png"
            ServiceType.UNKNOWN -> ""
        }

val ServiceType.iconCandidates: List<String>
    get() {
        val candidates = LinkedHashSet<String>()
        val primary = iconUrl.trim()
        if (primary.isNotEmpty()) {
            candidates += primary
        }

        if (this == ServiceType.TECHNITIUM) {
            candidates += "https://raw.githubusercontent.com/selfhst/icons/main/png/technitium.png"
            return candidates.toList()
        }

        if (this == ServiceType.DOCKHAND) {
            candidates += "https://raw.githubusercontent.com/selfhst/icons/main/png/dockhand.png"
            candidates += "https://dockhand.pro/favicon.ico"
            return candidates.toList()
        }

        if (this == ServiceType.DOCKMON) {
            candidates += "https://raw.githubusercontent.com/selfhst/icons/main/png/dockmon.png"
            candidates += "https://www.docker.com/wp-content/uploads/2022/03/Moby-logo.png"
            return candidates.toList()
        }

        if (this == ServiceType.KOMODO) {
            candidates += "https://raw.githubusercontent.com/selfhst/icons/main/png/komodo.png"
            return candidates.toList()
        }

        if (this == ServiceType.MALTRAIL) {
            candidates += "https://raw.githubusercontent.com/stamparm/maltrail/master/html/images/mlogo.png"
            return candidates.toList()
        }

        if (this == ServiceType.UPTIME_KUMA) {
            candidates += "https://raw.githubusercontent.com/selfhst/icons/main/png/uptime-kuma.png"
            return candidates.toList()
        }

        if (this == ServiceType.UNIFI_NETWORK) {
            return candidates.toList()
        }

        if (this == ServiceType.TRUENAS) {
            return candidates.toList()
        }

        if (primary.isEmpty()) return emptyList()

        val jsDelivrPrefix = "https://cdn.jsdelivr.net/gh/selfhst/icons/png/"
        if (primary.startsWith(jsDelivrPrefix)) {
            val slug = primary.removePrefix(jsDelivrPrefix)
            candidates += "https://raw.githubusercontent.com/selfhst/icons/main/png/$slug"
        }

        return candidates.toList()
    }

val ServiceType.fallbackIcon: ImageVector
    get() =
        when (this) {
            ServiceType.PORTAINER -> Icons.Default.Widgets
            ServiceType.PIHOLE -> Icons.Default.Security
            ServiceType.ADGUARD_HOME -> Icons.Default.Security
            ServiceType.TECHNITIUM -> Icons.Default.Dns
            ServiceType.PLEX -> Icons.Default.Storage
            ServiceType.JELLYSTAT -> Icons.Default.Storage
            ServiceType.BESZEL -> Icons.Default.Storage
            ServiceType.GITEA -> Icons.Default.Source
            ServiceType.NGINX_PROXY_MANAGER -> Icons.Default.Widgets
            ServiceType.PANGOLIN -> Icons.Default.VpnLock
            ServiceType.HEALTHCHECKS -> Icons.Default.CheckCircle
            ServiceType.LINUX_UPDATE -> Icons.Default.Source
            ServiceType.DOCKHAND -> Icons.Default.Hub
            ServiceType.DOCKMON -> Icons.Default.Hub
            ServiceType.KOMODO -> Icons.Default.Widgets
            ServiceType.MALTRAIL -> Icons.Default.Security
            ServiceType.UPTIME_KUMA -> Icons.Default.CheckCircle
            ServiceType.UNIFI_NETWORK -> Icons.Default.Router
            ServiceType.CRAFTY_CONTROLLER -> Icons.Default.Dns
            ServiceType.PATCHMON -> Icons.Default.Storage
            ServiceType.RADARR -> Icons.Default.Movie
            ServiceType.SONARR -> Icons.Default.Tv
            ServiceType.LIDARR -> Icons.Default.MusicNote
            ServiceType.QBITTORRENT -> Icons.Default.Download
            ServiceType.JELLYSEERR -> Icons.Default.Star
            ServiceType.PROWLARR -> Icons.Default.Search
            ServiceType.BAZARR -> Icons.Default.Subtitles
            ServiceType.GLUETUN -> Icons.Default.VpnLock
            ServiceType.FLARESOLVERR -> Icons.Default.LocalFireDepartment
            ServiceType.WAKAPI -> Icons.Default.CheckCircle
            ServiceType.PROXMOX -> Icons.Default.Dns
            ServiceType.TRUENAS -> Icons.Default.Storage
            ServiceType.HOME_ASSISTANT -> Icons.Default.Home
            ServiceType.IMMICH -> Icons.Default.PhotoLibrary
            ServiceType.NAVIDROME -> Icons.Default.MusicNote
            ServiceType.MINIFLUX -> Icons.Default.Source
            ServiceType.CHANGEDETECTION -> Icons.Default.Visibility
            ServiceType.VIKUNJA -> Icons.Default.CheckCircle
            ServiceType.LINKDING -> Icons.Default.Star
            ServiceType.GOTIFY -> Icons.Default.Notifications
            ServiceType.MEALIE -> Icons.Default.Restaurant
            ServiceType.AUDIOBOOKSHELF -> Icons.Default.Headphones
            ServiceType.PAPERLESS -> Icons.Default.Description
            ServiceType.JELLYFIN -> Icons.Default.Movie
            ServiceType.UNRAID -> Icons.Default.Storage
            ServiceType.PTERODACTYL -> Icons.Default.Dns
            ServiceType.CALAGOPUS -> Icons.Default.Dns
            ServiceType.UNKNOWN -> Icons.Default.Widgets
        }

/** Logos with black parts disappear on a dark tile: there the selfhst "-light" variant goes first. */
fun ServiceType.iconCandidatesFor(dark: Boolean): List<String> =
    if (dark && this == ServiceType.PROXMOX) listOf(selfhstIcon("proxmox", dark)) + iconCandidates else iconCandidates

fun selfhstIcon(
    slug: String,
    dark: Boolean,
): String = "https://cdn.jsdelivr.net/gh/selfhst/icons/png/$slug${if (dark) "-light" else ""}.png"
