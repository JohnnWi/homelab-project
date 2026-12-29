package com.homelab.app.domain.model

import com.homelab.app.util.ServiceType
import junit.framework.TestCase.assertEquals
import junit.framework.TestCase.assertNotNull
import junit.framework.TestCase.assertNull
import org.junit.Test

class BackupModelsTest {

    @Test
    fun `unraid credentials and connection settings survive backup`() {
        val entry = BackupServiceEntry(
            type = "unraid",
            label = "Unraid",
            url = "https://primary.invalid/prefix",
            apiKey = "test-key",
            fallbackUrl = "https://fallback.invalid/prefix",
            allowSelfSigned = true,
            isPreferred = true
        )
        val instance = requireNotNull(entry.toServiceInstance())
        assertEquals(ServiceType.UNRAID, instance.type)
        assertEquals(ServiceType.UNRAID, ServiceType.fromStoredName("UNRAID"))
        val restored = instance.toBackupEntry(isPreferred = true)
        assertEquals(entry.type, restored.type)
        assertEquals(entry.url, restored.url)
        assertEquals(entry.fallbackUrl, restored.fallbackUrl)
        assertEquals(entry.apiKey, restored.apiKey)
        assertEquals(entry.allowSelfSigned, restored.allowSelfSigned)
    }

    @Test
    fun `home assistant credentials and connection settings survive backup`() {
        val entry = BackupServiceEntry(
            type = "homeassistant",
            label = "Home Assistant",
            url = "https://primary.invalid/prefix",
            apiKey = "test-token",
            fallbackUrl = "https://fallback.invalid/prefix",
            allowSelfSigned = true,
            isPreferred = true
        )
        val instance = requireNotNull(entry.toServiceInstance())
        assertEquals(ServiceType.HOME_ASSISTANT, instance.type)
        assertEquals(ServiceType.HOME_ASSISTANT, ServiceType.fromStoredName("HOME_ASSISTANT"))
        val restored = instance.toBackupEntry(isPreferred = true)
        assertEquals(entry.type, restored.type)
        assertEquals(entry.url, restored.url)
        assertEquals(entry.fallbackUrl, restored.fallbackUrl)
        assertEquals(entry.apiKey, restored.apiKey)
        assertEquals(entry.allowSelfSigned, restored.allowSelfSigned)
    }

    @Test
    fun `immich credentials and connection settings survive backup`() {
        val entry = BackupServiceEntry(
            type = "immich",
            label = "Immich",
            url = "https://primary.invalid/prefix",
            apiKey = "test-key",
            fallbackUrl = "https://fallback.invalid/prefix",
            allowSelfSigned = true,
            isPreferred = true
        )
        val instance = requireNotNull(entry.toServiceInstance())
        assertEquals(ServiceType.IMMICH, instance.type)
        assertEquals(ServiceType.IMMICH, ServiceType.fromStoredName("IMMICH"))
        val restored = instance.toBackupEntry(isPreferred = true)
        assertEquals(entry.type, restored.type)
        assertEquals(entry.url, restored.url)
        assertEquals(entry.fallbackUrl, restored.fallbackUrl)
        assertEquals(entry.apiKey, restored.apiKey)
        assertEquals(entry.allowSelfSigned, restored.allowSelfSigned)
    }

    @Test
    fun `miniflux credentials and connection settings survive backup`() {
        val entry = BackupServiceEntry(
            type = "miniflux",
            label = "Miniflux",
            url = "https://primary.invalid/prefix",
            apiKey = "test-token",
            fallbackUrl = "https://fallback.invalid/prefix",
            allowSelfSigned = true,
            isPreferred = true
        )
        val instance = requireNotNull(entry.toServiceInstance())
        assertEquals(ServiceType.MINIFLUX, instance.type)
        listOf("MINIFLUX", "miniflux").forEach {
            assertEquals(ServiceType.MINIFLUX, ServiceType.fromStoredName(it))
        }
        val restored = instance.toBackupEntry(isPreferred = true)
        assertEquals(entry.type, restored.type)
        assertEquals(entry.url, restored.url)
        assertEquals(entry.fallbackUrl, restored.fallbackUrl)
        assertEquals(entry.apiKey, restored.apiKey)
        assertEquals(entry.allowSelfSigned, restored.allowSelfSigned)
    }

    @Test
    fun `linkding credentials and connection settings survive backup`() {
        val entry = BackupServiceEntry(
            type = "linkding",
            label = "Linkding",
            url = "https://primary.invalid/prefix",
            apiKey = "test-token",
            fallbackUrl = "https://fallback.invalid/prefix",
            allowSelfSigned = true,
            isPreferred = true
        )
        val instance = requireNotNull(entry.toServiceInstance())
        assertEquals(ServiceType.LINKDING, instance.type)
        listOf("LINKDING", "linkding").forEach {
            assertEquals(ServiceType.LINKDING, ServiceType.fromStoredName(it))
        }
        val restored = instance.toBackupEntry(isPreferred = true)
        assertEquals(entry.type, restored.type)
        assertEquals(entry.url, restored.url)
        assertEquals(entry.fallbackUrl, restored.fallbackUrl)
        assertEquals(entry.apiKey, restored.apiKey)
        assertEquals(entry.allowSelfSigned, restored.allowSelfSigned)
    }

    @Test
    fun `gotify credentials and connection settings survive backup`() {
        val entry = BackupServiceEntry(
            type = "gotify",
            label = "Gotify",
            url = "https://primary.invalid/prefix",
            apiKey = "test-token",
            fallbackUrl = "https://fallback.invalid/prefix",
            allowSelfSigned = true,
            isPreferred = true
        )
        val instance = requireNotNull(entry.toServiceInstance())
        assertEquals(ServiceType.GOTIFY, instance.type)
        listOf("GOTIFY", "gotify").forEach {
            assertEquals(ServiceType.GOTIFY, ServiceType.fromStoredName(it))
        }
        val restored = instance.toBackupEntry(isPreferred = true)
        assertEquals(entry.type, restored.type)
        assertEquals(entry.url, restored.url)
        assertEquals(entry.fallbackUrl, restored.fallbackUrl)
        assertEquals(entry.apiKey, restored.apiKey)
        assertEquals(entry.allowSelfSigned, restored.allowSelfSigned)
    }

    @Test
    fun `mealie credentials and connection settings survive backup`() {
        val entry = BackupServiceEntry(
            type = "mealie",
            label = "Mealie",
            url = "https://primary.invalid/prefix",
            apiKey = "test-token",
            fallbackUrl = "https://fallback.invalid/prefix",
            allowSelfSigned = true,
            isPreferred = true
        )
        val instance = requireNotNull(entry.toServiceInstance())
        assertEquals(ServiceType.MEALIE, instance.type)
        listOf("MEALIE", "mealie").forEach {
            assertEquals(ServiceType.MEALIE, ServiceType.fromStoredName(it))
        }
        val restored = instance.toBackupEntry(isPreferred = true)
        assertEquals(entry.type, restored.type)
        assertEquals(entry.url, restored.url)
        assertEquals(entry.fallbackUrl, restored.fallbackUrl)
        assertEquals(entry.apiKey, restored.apiKey)
        assertEquals(entry.allowSelfSigned, restored.allowSelfSigned)
    }

    @Test
    fun `audiobookshelf credentials and connection settings survive backup`() {
        val entry = BackupServiceEntry(
            type = "audiobookshelf",
            label = "Audiobookshelf",
            url = "https://primary.invalid/prefix",
            apiKey = "test-token",
            fallbackUrl = "https://fallback.invalid/prefix",
            allowSelfSigned = true,
            isPreferred = true
        )
        val instance = requireNotNull(entry.toServiceInstance())
        assertEquals(ServiceType.AUDIOBOOKSHELF, instance.type)
        listOf("AUDIOBOOKSHELF", "audiobookshelf").forEach {
            assertEquals(ServiceType.AUDIOBOOKSHELF, ServiceType.fromStoredName(it))
        }
        val restored = instance.toBackupEntry(isPreferred = true)
        assertEquals(entry.type, restored.type)
        assertEquals(entry.url, restored.url)
        assertEquals(entry.fallbackUrl, restored.fallbackUrl)
        assertEquals(entry.apiKey, restored.apiKey)
        assertEquals(entry.allowSelfSigned, restored.allowSelfSigned)
    }

    @Test
    fun `paperless credentials and connection settings survive backup`() {
        val entry = BackupServiceEntry(
            type = "paperless",
            label = "Paperless-ngx",
            url = "https://primary.invalid/prefix",
            apiKey = "test-token",
            fallbackUrl = "https://fallback.invalid/prefix",
            allowSelfSigned = true,
            isPreferred = true
        )
        val instance = requireNotNull(entry.toServiceInstance())
        assertEquals(ServiceType.PAPERLESS, instance.type)
        listOf("PAPERLESS", "PAPERLESS_NGX", "PAPERLESSNGX", "paperless-ngx").forEach {
            assertEquals(ServiceType.PAPERLESS, ServiceType.fromStoredName(it))
        }
        val restored = instance.toBackupEntry(isPreferred = true)
        assertEquals(entry.type, restored.type)
        assertEquals(entry.url, restored.url)
        assertEquals(entry.fallbackUrl, restored.fallbackUrl)
        assertEquals(entry.apiKey, restored.apiKey)
        assertEquals(entry.allowSelfSigned, restored.allowSelfSigned)
    }

    @Test
    fun `jellyfin credentials and connection settings survive backup`() {
        val entry = BackupServiceEntry(
            type = "jellyfin",
            label = "Jellyfin",
            url = "https://primary.invalid/prefix",
            apiKey = "test-key",
            fallbackUrl = "https://fallback.invalid/prefix",
            allowSelfSigned = true,
            isPreferred = true
        )
        val instance = requireNotNull(entry.toServiceInstance())
        assertEquals(ServiceType.JELLYFIN, instance.type)
        assertEquals(ServiceType.JELLYFIN, ServiceType.fromStoredName("JELLYFIN"))
        val restored = instance.toBackupEntry(isPreferred = true)
        assertEquals(entry.type, restored.type)
        assertEquals(entry.url, restored.url)
        assertEquals(entry.fallbackUrl, restored.fallbackUrl)
        assertEquals(entry.apiKey, restored.apiKey)
        assertEquals(entry.allowSelfSigned, restored.allowSelfSigned)
    }

    @Test
    fun `backup mapper roundtrip covers home and arr services`() {
        val covered = ServiceType.entries.filter { it != ServiceType.UNKNOWN }

        covered.forEach { type ->
            val key = BackupServiceTypeMapper.backupKey(type)
            assertEquals(type, BackupServiceTypeMapper.serviceType(key))
        }
    }

    @Test
    fun `backup entry for qbittorrent is converted back to service instance`() {
        val entry = BackupServiceEntry(
            type = "qbittorrent",
            label = "qB Home",
            url = "https://qb.local",
            username = "admin",
            password = "secret",
            fallbackUrl = "https://qb.example.com",
            allowSelfSigned = true,
            isPreferred = true
        )

        val instance = entry.toServiceInstance()

        assertNotNull(instance)
        assertEquals(ServiceType.QBITTORRENT, instance?.type)
        assertEquals("qB Home", instance?.label)
        assertEquals("admin", instance?.username)
        assertEquals("secret", instance?.password)
        assertEquals("https://qb.example.com", instance?.fallbackUrl)
        assertEquals(true, instance?.allowSelfSigned)
    }

    @Test
    fun `unknown backup key is ignored`() {
        val entry = BackupServiceEntry(
            type = "readarr",
            label = "Readarr",
            url = "https://readarr.local",
            allowSelfSigned = false,
            isPreferred = false
        )

        assertNull(entry.toServiceInstance())
    }

    @Test
    fun `linux update backup mapper uses linux_update key`() {
        assertEquals("linux_update", BackupServiceTypeMapper.backupKey(ServiceType.LINUX_UPDATE))
        assertEquals(ServiceType.LINUX_UPDATE, BackupServiceTypeMapper.serviceType("linux_update"))
    }

    @Test
    fun `truenas backup mapper accepts scale and core aliases`() {
        assertEquals("truenas", BackupServiceTypeMapper.backupKey(ServiceType.TRUENAS))
        assertEquals(ServiceType.TRUENAS, BackupServiceTypeMapper.serviceType("truenas"))
        assertEquals(ServiceType.TRUENAS, BackupServiceTypeMapper.serviceType("truenas_scale"))
        assertEquals(ServiceType.TRUENAS, BackupServiceTypeMapper.serviceType("truenas-core"))
    }

    @Test
    fun `pangolin backup mapper and conversion stay stable`() {
        assertEquals("pangolin", BackupServiceTypeMapper.backupKey(ServiceType.PANGOLIN))
        assertEquals(ServiceType.PANGOLIN, BackupServiceTypeMapper.serviceType("pangolin"))

        val entry = BackupServiceEntry(
            type = "pangolin",
            label = "Pangolin Edge",
            url = "https://pangolin.local",
            apiKey = "pangolin-key",
            fallbackUrl = "https://pangolin.example.com",
            allowSelfSigned = false,
            isPreferred = true
        )

        val instance = entry.toServiceInstance()
        assertNotNull(instance)
        assertEquals(ServiceType.PANGOLIN, instance?.type)
        assertEquals("pangolin-key", instance?.apiKey)
        assertEquals("https://pangolin.example.com", instance?.fallbackUrl)
    }

    @Test
    fun `pihole auth mode mapping stays stable`() {
        assertEquals(PiHoleAuthMode.SESSION, BackupServiceTypeMapper.piholeAuthMode("session"))
        assertEquals(PiHoleAuthMode.LEGACY, BackupServiceTypeMapper.piholeAuthMode("legacy"))
        assertNull(BackupServiceTypeMapper.piholeAuthMode("invalid"))

        assertEquals("session", BackupServiceTypeMapper.backupAuthMode(PiHoleAuthMode.SESSION))
        assertEquals("legacy", BackupServiceTypeMapper.backupAuthMode(PiHoleAuthMode.LEGACY))
        assertNull(BackupServiceTypeMapper.backupAuthMode(null))
    }
}
