package com.homelab.app.domain.manager

import androidx.appcompat.app.AppCompatDelegate
import androidx.core.os.LocaleListCompat
import com.homelab.app.BuildConfig
import com.homelab.app.data.repository.LanguageMode
import com.homelab.app.data.repository.LocalPreferencesRepository
import com.homelab.app.data.repository.ServiceInstancesRepository
import com.homelab.app.data.repository.ThemeMode
import com.homelab.app.domain.model.BackupEnvelope
import com.homelab.app.domain.model.BackupServiceTypeMapper
import com.homelab.app.domain.model.BackupSettings
import com.homelab.app.domain.model.toBackupEntry
import com.homelab.app.domain.model.toServiceInstance
import com.homelab.app.util.BackupCrypto
import com.homelab.app.util.ServiceType
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withContext
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class BackupManager
    @Inject
    constructor(
        private val repository: ServiceInstancesRepository,
        private val preferences: LocalPreferencesRepository,
    ) {
        private val json = Json { ignoreUnknownKeys = true }

        data class PreviewInfo(
            val totalFound: Int,
            val unknownCount: Int,
            val envelope: BackupEnvelope,
        )

        suspend fun exportBackup(
            password: String,
            includedTypes: Set<ServiceType>? = null,
        ): ByteArray {
            val instances = repository.getAllInstances()
            val filteredInstances =
                if (includedTypes.isNullOrEmpty()) {
                    instances
                } else {
                    instances.filter { includedTypes.contains(it.type) }
                }
            val preferredIdsByType = repository.preferredInstanceIdByType.first()

            val entries =
                filteredInstances.map { instance ->
                    val isPref = preferredIdsByType[instance.type] == instance.id
                    instance.toBackupEntry(isPreferred = isPref ?: false)
                }

            val dateFormat =
                SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply {
                    timeZone = TimeZone.getTimeZone("UTC")
                }
            val exportedAt = dateFormat.format(Date())

            val envelope =
                BackupEnvelope(
                    version = BackupEnvelope.CURRENT_VERSION,
                    exportedAt = exportedAt,
                    appVersion = BuildConfig.VERSION_NAME,
                    services = entries,
                    settings = currentSettings(),
                )

            val jsonString = json.encodeToString(envelope)
            val data = jsonString.toByteArray(Charsets.UTF_8)

            return BackupCrypto.encrypt(data, password)
        }

        fun decryptAndPreview(
            data: ByteArray,
            password: String,
        ): PreviewInfo {
            val decryptedData = BackupCrypto.decrypt(data, password)
            val jsonString = String(decryptedData, Charsets.UTF_8)
            val envelope = json.decodeFromString<BackupEnvelope>(jsonString)

            if (envelope.version != BackupEnvelope.CURRENT_VERSION) throw BackupCrypto.UnsupportedVersionException()
            val knownCount = envelope.services.count { BackupServiceTypeMapper.serviceType(it.type) != null }
            val unknownCount = envelope.services.size - knownCount

            return PreviewInfo(
                totalFound = envelope.services.size,
                unknownCount = unknownCount,
                envelope = envelope,
            )
        }

        suspend fun applyBackup(
            envelope: BackupEnvelope,
            selectedTypes: Set<ServiceType>,
        ): Int {
            if (envelope.version != BackupEnvelope.CURRENT_VERSION) throw BackupCrypto.UnsupportedVersionException()
            if (selectedTypes.isEmpty()) return 0

            val entriesByType =
                envelope.services
                    .mapNotNull { entry ->
                        val instance = entry.toServiceInstance() ?: return@mapNotNull null
                        if (!selectedTypes.contains(instance.type)) return@mapNotNull null
                        instance to entry.isPreferred
                    }.groupBy(keySelector = { it.first.type }, valueTransform = { it })

            require(entriesByType.keys == selectedTypes) { "Selected services missing from backup" }
            val restoredCount = repository.replaceFromBackup(entriesByType)
            // Settings come after the services are committed and are not part of that transaction:
            // if writing them fails, the exception reports a restore error while the restored
            // services stay in place and consistent.
            envelope.settings?.let { applySettings(it) }
            return restoredCount
        }

        private suspend fun currentSettings() =
            BackupSettings(
                theme =
                    preferences.themeMode
                        .first()
                        .name
                        .lowercase(Locale.ROOT),
                language = preferences.languageMode.first().code,
                hiddenServices = preferences.hiddenServices.first().sorted(),
                serviceOrder = preferences.serviceOrder.first().map { it.name },
            )

        /** Values this version does not know are skipped, like unknown services. */
        private suspend fun applySettings(settings: BackupSettings) {
            ThemeMode.entries
                .find { it.name.equals(settings.theme, ignoreCase = true) }
                ?.let { preferences.setThemeMode(it) }
            settings.hiddenServices?.let { keys ->
                preferences.setHiddenServices(keys.mapNotNull(BackupServiceTypeMapper::settingsServiceType).toSet())
            }
            settings.serviceOrder?.let { keys ->
                preferences.setServiceOrder(keys.mapNotNull(BackupServiceTypeMapper::settingsServiceType))
            }
            // Last, because changing the locale can recreate the activity.
            LanguageMode.entries.find { it.code.equals(settings.language, ignoreCase = true) }?.let { language ->
                preferences.setLanguageMode(language)
                withContext(Dispatchers.Main) {
                    AppCompatDelegate.setApplicationLocales(LocaleListCompat.forLanguageTags(language.code))
                }
            }
        }
    }
