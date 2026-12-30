package com.homelab.app.domain.manager

import androidx.appcompat.app.AppCompatDelegate
import androidx.core.os.LocaleListCompat
import com.homelab.app.MainDispatcherRule
import com.homelab.app.data.repository.LanguageMode
import com.homelab.app.data.repository.LocalPreferencesRepository
import com.homelab.app.data.repository.ServiceInstancesRepository
import com.homelab.app.data.repository.ThemeMode
import com.homelab.app.domain.model.BackupEnvelope
import com.homelab.app.domain.model.BackupSettings
import com.homelab.app.domain.model.ServiceInstance
import com.homelab.app.util.ServiceType
import io.mockk.Runs
import io.mockk.coEvery
import io.mockk.coVerify
import io.mockk.coVerifyOrder
import io.mockk.every
import io.mockk.just
import io.mockk.mockk
import io.mockk.mockkStatic
import io.mockk.unmockkAll
import io.mockk.verify
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import java.io.IOException

class BackupManagerTest {
    @get:Rule
    val mainDispatcherRule = MainDispatcherRule()

    private val repository = mockk<ServiceInstancesRepository>()
    private val preferences = mockk<LocalPreferencesRepository>(relaxUnitFun = true)
    private val locales = mockk<LocaleListCompat>()
    private val manager = BackupManager(repository, preferences)
    private val selected = setOf(ServiceType.GITEA)

    @Before
    fun setUp() {
        mockkStatic(AppCompatDelegate::class, LocaleListCompat::class)
        every { LocaleListCompat.forLanguageTags("it") } returns locales
        every { AppCompatDelegate.setApplicationLocales(any()) } just Runs

        coEvery { repository.getAllInstances() } returns
            listOf(
                ServiceInstance(id = "1", type = ServiceType.GITEA, label = "Git", url = "https://git.invalid", token = "t"),
            )
        every { repository.preferredInstanceIdByType } returns flowOf(mapOf(ServiceType.GITEA to "1"))
        coEvery { repository.replaceFromBackup(any()) } returns 1

        every { preferences.themeMode } returns flowOf(ThemeMode.DARK)
        every { preferences.languageMode } returns flowOf(LanguageMode.ITALIAN)
        every { preferences.hiddenServices } returns flowOf(setOf("PLEX"))
        every { preferences.serviceOrder } returns flowOf(listOf(ServiceType.GITEA, ServiceType.PIHOLE))
    }

    @After
    fun tearDown() = unmockkAll()

    private suspend fun exportedEnvelope(): BackupEnvelope {
        val preview = manager.decryptAndPreview(manager.exportBackup("secret1"), "secret1")
        assertEquals(1, preview.totalFound)
        assertEquals(0, preview.unknownCount)
        return preview.envelope
    }

    @Test
    fun `settings are exported and applied after the services`() =
        runTest {
            val envelope = exportedEnvelope()
            assertEquals(BackupSettings("dark", "it", listOf("PLEX"), listOf("GITEA", "PIHOLE")), envelope.settings)

            assertEquals(1, manager.applyBackup(envelope, selected))

            coVerifyOrder {
                repository.replaceFromBackup(any())
                preferences.setThemeMode(ThemeMode.DARK)
                preferences.setHiddenServices(setOf(ServiceType.PLEX))
                preferences.setServiceOrder(listOf(ServiceType.GITEA, ServiceType.PIHOLE))
                preferences.setLanguageMode(LanguageMode.ITALIAN)
                AppCompatDelegate.setApplicationLocales(locales)
            }
        }

    @Test
    fun `missing or unknown settings leave preferences untouched`() =
        runTest {
            val envelope = exportedEnvelope()

            manager.applyBackup(envelope.copy(settings = null), selected)
            manager.applyBackup(envelope.copy(settings = BackupSettings(theme = "sepia", language = "xx")), selected)

            verifyNoSettingsWritten()
        }

    @Test
    fun `failed service restore does not touch settings`() =
        runTest {
            val envelope = exportedEnvelope()
            coEvery { repository.replaceFromBackup(any()) } throws IOException("services")

            assertTrue(runCatching { manager.applyBackup(envelope, selected) }.exceptionOrNull() is IOException)

            verifyNoSettingsWritten()
        }

    @Test
    fun `settings failure is reported without rolling back services`() =
        runTest {
            val envelope = exportedEnvelope()
            coEvery { preferences.setThemeMode(any()) } throws IOException("settings")

            assertEquals("settings", runCatching { manager.applyBackup(envelope, selected) }.exceptionOrNull()?.message)

            coVerify(exactly = 1) { repository.replaceFromBackup(any()) }
        }

    private fun verifyNoSettingsWritten() {
        coVerify(exactly = 0) {
            preferences.setThemeMode(any())
            preferences.setLanguageMode(any())
            preferences.setHiddenServices(any())
            preferences.setServiceOrder(any())
        }
        verify(exactly = 0) { AppCompatDelegate.setApplicationLocales(any()) }
    }
}
