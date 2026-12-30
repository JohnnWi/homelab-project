package com.homelab.app.domain.model

import com.homelab.app.util.ServiceType
import kotlinx.serialization.Serializable
import java.util.UUID

// MARK: - Backup Envelope

@Serializable
data class BackupEnvelope(
    val version: Int,
    val exportedAt: String,
    val appVersion: String,
    val services: List<BackupServiceEntry>,
    // Optional: absent in backups made before this field existed.
    val settings: BackupSettings? = null
) {
    companion object {
        const val CURRENT_VERSION = 1
    }
}

// MARK: - Backup Settings

/** Appearance and Home preferences. Every field is optional: a missing one leaves the preference untouched. */
@Serializable
data class BackupSettings(
    val theme: String? = null,
    val language: String? = null,
    val hiddenServices: List<String>? = null,
    val serviceOrder: List<String>? = null
)

// MARK: - Backup Service Entry

@Serializable
data class BackupServiceEntry(
    val type: String,
    val label: String,
    val url: String,
    val token: String? = null,
    val proxmoxCsrfToken: String? = null,
    val username: String? = null,
    val apiKey: String? = null,
    val piholePassword: String? = null,
    val piholeAuthMode: String? = null,
    val fallbackUrl: String? = null,
    val allowSelfSigned: Boolean,
    val password: String? = null,
    val isPreferred: Boolean,
    val proxmoxAuthMode: String? = null,
    val proxmoxRealm: String? = null,
    val unifiAuthMode: String? = null
)

// MARK: - ServiceType ↔ Backup String Mapping

object BackupServiceTypeMapper {

    /** Canonical lowercase backup key for a given ServiceType. */
    fun backupKey(type: ServiceType): String {
        return when (type) {
            ServiceType.PORTAINER -> "portainer"
            ServiceType.PIHOLE -> "pihole"
            ServiceType.ADGUARD_HOME -> "adguard_home"
            ServiceType.TECHNITIUM -> "technitium"
            ServiceType.BESZEL -> "beszel"
            ServiceType.HEALTHCHECKS -> "healthchecks"
            ServiceType.LINUX_UPDATE -> "linux_update"
            ServiceType.DOCKHAND -> "dockhand"
            ServiceType.DOCKMON -> "dockmon"
            ServiceType.KOMODO -> "komodo"
            ServiceType.MALTRAIL -> "maltrail"
            ServiceType.UPTIME_KUMA -> "uptime_kuma"
            ServiceType.UNIFI_NETWORK -> "unifi_network"
            ServiceType.CRAFTY_CONTROLLER -> "crafty_controller"
            ServiceType.GITEA -> "gitea"
            ServiceType.NGINX_PROXY_MANAGER -> "nginx_proxy_manager"
            ServiceType.PANGOLIN -> "pangolin"
            ServiceType.PATCHMON -> "patchmon"
            ServiceType.JELLYSTAT -> "jellystat"
            ServiceType.PLEX -> "plex"
            ServiceType.RADARR -> "radarr"
            ServiceType.SONARR -> "sonarr"
            ServiceType.LIDARR -> "lidarr"
            ServiceType.QBITTORRENT -> "qbittorrent"
            ServiceType.JELLYSEERR -> "jellyseerr"
            ServiceType.PROWLARR -> "prowlarr"
            ServiceType.BAZARR -> "bazarr"
            ServiceType.GLUETUN -> "gluetun"
            ServiceType.FLARESOLVERR -> "flaresolverr"
            ServiceType.WAKAPI -> "wakapi"
            ServiceType.PROXMOX -> "proxmox"
            ServiceType.TRUENAS -> "truenas"
            ServiceType.HOME_ASSISTANT -> "homeassistant"
            ServiceType.IMMICH -> "immich"
            ServiceType.NAVIDROME -> "navidrome"
            ServiceType.MINIFLUX -> "miniflux"
            ServiceType.CHANGEDETECTION -> "changedetection"
            ServiceType.VIKUNJA -> "vikunja"
            ServiceType.LINKDING -> "linkding"
            ServiceType.GOTIFY -> "gotify"
            ServiceType.MEALIE -> "mealie"
            ServiceType.AUDIOBOOKSHELF -> "audiobookshelf"
            ServiceType.PAPERLESS -> "paperless"
            ServiceType.JELLYFIN -> "jellyfin"
            ServiceType.UNRAID -> "unraid"
            ServiceType.PTERODACTYL -> "pterodactyl"
            ServiceType.CALAGOPUS -> "calagopus"
            ServiceType.UNKNOWN -> "unknown"
        }
    }

    /** Resolve a backup key string back to a ServiceType, or null if unknown. */
    fun serviceType(key: String): ServiceType? {
        val normalized = key.lowercase().trim()
        return when (normalized) {
            "portainer" -> ServiceType.PORTAINER
            "pihole" -> ServiceType.PIHOLE
            "adguard_home", "adguardhome" -> ServiceType.ADGUARD_HOME
            "technitium", "technitium_dns", "technitium-dns" -> ServiceType.TECHNITIUM
            "beszel" -> ServiceType.BESZEL
            "healthchecks" -> ServiceType.HEALTHCHECKS
            "linux_update", "linuxupdate", "linux-update" -> ServiceType.LINUX_UPDATE
            "dockhand" -> ServiceType.DOCKHAND
            "dockmon" -> ServiceType.DOCKMON
            "komodo" -> ServiceType.KOMODO
            "maltrail" -> ServiceType.MALTRAIL
            "uptime_kuma", "uptime-kuma", "uptimekuma" -> ServiceType.UPTIME_KUMA
            "unifi_network", "unifi-network", "unifinetwork", "unifi", "ubiquiti", "ubiquiti_network" -> ServiceType.UNIFI_NETWORK
            "gitea" -> ServiceType.GITEA
            "nginx_proxy_manager", "nginxproxymanager" -> ServiceType.NGINX_PROXY_MANAGER
            "pangolin" -> ServiceType.PANGOLIN
            "patchmon" -> ServiceType.PATCHMON
            "jellystat" -> ServiceType.JELLYSTAT
            "plex" -> ServiceType.PLEX
            "radarr" -> ServiceType.RADARR
            "sonarr" -> ServiceType.SONARR
            "lidarr" -> ServiceType.LIDARR
            "qbittorrent" -> ServiceType.QBITTORRENT
            "jellyseerr" -> ServiceType.JELLYSEERR
            "prowlarr" -> ServiceType.PROWLARR
            "bazarr" -> ServiceType.BAZARR
            "gluetun" -> ServiceType.GLUETUN
            "flaresolverr" -> ServiceType.FLARESOLVERR
            "wakapi" -> ServiceType.WAKAPI
            "crafty_controller", "crafty" -> ServiceType.CRAFTY_CONTROLLER
            "proxmox" -> ServiceType.PROXMOX
            "homeassistant", "home_assistant", "home-assistant" -> ServiceType.HOME_ASSISTANT
            "immich" -> ServiceType.IMMICH
            "navidrome" -> ServiceType.NAVIDROME
            "miniflux" -> ServiceType.MINIFLUX
            "changedetection" -> ServiceType.CHANGEDETECTION
            "vikunja" -> ServiceType.VIKUNJA
            "linkding" -> ServiceType.LINKDING
            "gotify" -> ServiceType.GOTIFY
            "mealie" -> ServiceType.MEALIE
            "audiobookshelf" -> ServiceType.AUDIOBOOKSHELF
            "paperless", "paperless_ngx", "paperless-ngx", "paperlessngx" -> ServiceType.PAPERLESS
            "jellyfin" -> ServiceType.JELLYFIN
            "unraid" -> ServiceType.UNRAID
            "truenas", "truenas_scale", "truenas-scale", "truenasscale",
            "truenas_core", "truenas-core", "truenascore" -> ServiceType.TRUENAS
            "pterodactyl" -> ServiceType.PTERODACTYL
            "calagopus" -> ServiceType.CALAGOPUS
            else -> null
        }
    }

    /**
     * Resolve a service key from [BackupSettings]. Each platform writes its own stored keys,
     * so the backup aliases cover the ones only the other platform uses.
     */
    fun settingsServiceType(key: String): ServiceType? {
        return ServiceType.fromStoredName(key).takeUnless { it == ServiceType.UNKNOWN } ?: serviceType(key)
    }

    /** PiHoleAuthMode string mapping. */
    fun piholeAuthMode(string: String?): PiHoleAuthMode? {
        return when (string?.lowercase()) {
            "session" -> PiHoleAuthMode.SESSION
            "legacy" -> PiHoleAuthMode.LEGACY
            else -> null
        }
    }

    fun backupAuthMode(mode: PiHoleAuthMode?): String? {
        return when (mode) {
            PiHoleAuthMode.SESSION -> "session"
            PiHoleAuthMode.LEGACY -> "legacy"
            null -> null
        }
    }
}

// MARK: - Conversion Helpers

fun ServiceInstance.toBackupEntry(isPreferred: Boolean): BackupServiceEntry {
    return BackupServiceEntry(
        type = BackupServiceTypeMapper.backupKey(type),
        label = label, // in iOS it was displayLabel, here label is equivalent
        url = url,
        token = token.ifBlank { null },
        proxmoxCsrfToken = proxmoxCsrfToken,
        proxmoxAuthMode = proxmoxAuthMode,
        proxmoxRealm = proxmoxRealm,
        unifiAuthMode = unifiAuthMode,
        username = username,
        apiKey = apiKey,
        piholePassword = piholePassword,
        piholeAuthMode = BackupServiceTypeMapper.backupAuthMode(piholeAuthMode),
        fallbackUrl = fallbackUrl,
        allowSelfSigned = allowSelfSigned,
        password = password,
        isPreferred = isPreferred
    )
}

fun BackupServiceEntry.toServiceInstance(): ServiceInstance? {
    val mappedType = BackupServiceTypeMapper.serviceType(type) ?: return null
    return ServiceInstance(
        id = UUID.randomUUID().toString(),
        type = mappedType,
        label = label,
        url = url,
        token = token ?: "",
        proxmoxCsrfToken = proxmoxCsrfToken,
        proxmoxAuthMode = proxmoxAuthMode,
        proxmoxRealm = proxmoxRealm,
        unifiAuthMode = unifiAuthMode,
        username = username,
        apiKey = apiKey,
        piholePassword = piholePassword,
        piholeAuthMode = BackupServiceTypeMapper.piholeAuthMode(piholeAuthMode),
        fallbackUrl = fallbackUrl,
        allowSelfSigned = allowSelfSigned,
        password = password
    )
}
