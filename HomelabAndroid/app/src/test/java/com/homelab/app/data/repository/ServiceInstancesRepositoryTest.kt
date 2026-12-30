package com.homelab.app.data.repository

import com.homelab.app.data.local.SettingsManager
import com.homelab.app.data.local.dao.ServiceInstanceDao
import com.homelab.app.data.local.entity.ServiceInstanceEntity
import com.homelab.app.domain.model.ServiceConnection
import com.homelab.app.domain.model.ServiceInstance
import com.homelab.app.util.ServiceType
import io.mockk.coEvery
import io.mockk.every
import io.mockk.mockk
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class ServiceInstancesRepositoryTest {
    @Test
    fun `migrates legacy single-instance data only once`() =
        runTest {
            val dao = FakeServiceInstanceDao()
            val state =
                SettingsState(
                    legacy =
                        mutableMapOf(
                            ServiceType.PIHOLE to
                                ServiceConnection(
                                    type = ServiceType.PIHOLE,
                                    url = "https://pihole.local",
                                    token = "sid123",
                                    piholePassword = "secret",
                                ),
                        ),
                )
            val repository = ServiceInstancesRepository(dao, settingsManager(state))

            repository.migrateLegacyDataIfNeeded()
            repository.migrateLegacyDataIfNeeded()

            val migrated = dao.getByType(ServiceType.PIHOLE.name)
            assertEquals(1, migrated.size)
            assertEquals(ServiceType.PIHOLE.displayName, migrated.single().label)
            assertEquals(migrated.single().id, state.preferred.value[ServiceType.PIHOLE])
            assertNull(state.legacy[ServiceType.PIHOLE])
            assertTrue(state.migrated.value)
        }

    @Test
    fun `two instances of same type coexist and preferred repairs after delete`() =
        runTest {
            val dao = FakeServiceInstanceDao()
            val state = SettingsState()
            val repository = ServiceInstancesRepository(dao, settingsManager(state))
            val first =
                ServiceInstance(
                    id = "instance-1",
                    type = ServiceType.GITEA,
                    label = "Main",
                    url = "https://gitea-main.local",
                    token = "token-1",
                )
            val second =
                ServiceInstance(
                    id = "instance-2",
                    type = ServiceType.GITEA,
                    label = "Backup",
                    url = "https://gitea-backup.local",
                    token = "token-2",
                )

            repository.saveInstance(first)
            repository.saveInstance(second)
            assertEquals(2, dao.getByType(ServiceType.GITEA.name).size)
            repository.setPreferredInstance(ServiceType.GITEA, second.id)
            repository.deleteInstance(second.id)

            assertEquals(1, dao.getByType(ServiceType.GITEA.name).size)
            assertEquals(first.id, state.preferred.value[ServiceType.GITEA])
            assertEquals(first.id, repository.getPreferredInstance(ServiceType.GITEA)?.id)
            assertNull(repository.getInstance(second.id))
        }

    @Test
    fun `failed preference write restores previous rows`() =
        runTest {
            val dao = FakeServiceInstanceDao()
            val settings = settingsManager(SettingsState())
            val repository = ServiceInstancesRepository(dao, settings)
            val original =
                ServiceInstance(
                    id = "old",
                    type = ServiceType.GITEA,
                    label = "Test",
                    url = "https://example.invalid",
                    token = "test",
                )
            repository.saveInstance(original)
            coEvery { settings.setPreferredInstanceIds(any()) } throws IllegalStateException()
            val result =
                runCatching {
                    repository.replaceFromBackup(mapOf(original.type to listOf(original.copy(id = "new") to true)))
                }
            assertTrue(result.isFailure)
            assertEquals(listOf(original), repository.getAllInstances())
        }

    @Test
    fun `failed legacy decoding keeps record and migration pending`() =
        runTest {
            val type = ServiceType.PIHOLE
            val state = SettingsState()
            val settings = settingsManager(state)
            val dao = FakeServiceInstanceDao()
            coEvery { settings.getLegacyConnection(type) } throws SettingsManager.LegacyDecodeException()
            ServiceInstancesRepository(dao, settings).migrateLegacyDataIfNeeded()
            io.mockk.coVerify(exactly = 0) { settings.removeLegacyConnection(type) }
            assertTrue(dao.getAll().isEmpty())
            assertTrue(!state.migrated.value)
        }

    private fun settingsManager(state: SettingsState): SettingsManager =
        mockk(relaxed = true) {
            every { serviceInstancesMigrated } returns state.migrated
            every { preferredInstanceIds } returns state.preferred
            every { preferredInstanceId(any()) } answers {
                val type = invocation.args[0] as ServiceType
                state.preferred.map { it[type] }
            }

            coEvery { getLegacyConnection(any()) } coAnswers {
                state.legacy[invocation.args[0] as ServiceType]
            }
            coEvery { removeLegacyConnection(any()) } coAnswers {
                state.legacy.remove(invocation.args[0] as ServiceType)
            }
            coEvery { setPreferredInstanceId(any(), any()) } coAnswers {
                val type = invocation.args[0] as ServiceType
                val id = invocation.args[1] as String?
                state.preferred.value =
                    state.preferred.value
                        .toMutableMap()
                        .apply { put(type, id) }
            }
            coEvery { setServiceInstancesMigrated(any()) } coAnswers {
                state.migrated.value = invocation.args[0] as Boolean
            }
        }
}

private data class SettingsState(
    val migrated: MutableStateFlow<Boolean> = MutableStateFlow(false),
    val preferred: MutableStateFlow<Map<ServiceType, String?>> = MutableStateFlow(emptyMap()),
    val legacy: MutableMap<ServiceType, ServiceConnection?> = mutableMapOf(),
)

private class FakeServiceInstanceDao : ServiceInstanceDao {
    private val state = MutableStateFlow<List<ServiceInstanceEntity>>(emptyList())

    override fun observeAll(): Flow<List<ServiceInstanceEntity>> = state

    override suspend fun getAll(): List<ServiceInstanceEntity> = state.value

    override suspend fun getById(id: String): ServiceInstanceEntity? = state.value.firstOrNull { it.id == id }

    override suspend fun getByType(type: String): List<ServiceInstanceEntity> =
        state.value.filter { it.type == type }.sortedWith(compareBy<ServiceInstanceEntity> { it.label }.thenBy { it.id })

    override suspend fun upsert(entity: ServiceInstanceEntity) {
        state.value = state.value.filterNot { it.id == entity.id } + entity
    }

    override suspend fun upsertAll(entities: List<ServiceInstanceEntity>) {
        val ids = entities.map { it.id }.toSet()
        state.value = state.value.filterNot { it.id in ids } + entities
    }

    override suspend fun deleteById(id: String) {
        state.value = state.value.filterNot { it.id == id }
    }

    override suspend fun deleteAll() {
        state.value = emptyList()
    }
}

private fun ServiceInstance.toEntity(): ServiceInstanceEntity =
    ServiceInstanceEntity(
        id = id,
        type = type.name,
        label = label,
        url = url,
        token = token,
        username = username,
        apiKey = apiKey,
        piholePassword = piholePassword,
        piholeAuthMode = piholeAuthMode?.name,
        fallbackUrl = fallbackUrl,
        allowSelfSigned = allowSelfSigned,
        password = password,
    )
