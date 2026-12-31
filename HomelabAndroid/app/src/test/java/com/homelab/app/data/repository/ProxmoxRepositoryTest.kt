package com.homelab.app.data.repository

import com.homelab.app.data.remote.api.ProxmoxApi
import com.homelab.app.data.remote.dto.proxmox.ProxmoxReplicationJob
import com.homelab.app.data.remote.dto.proxmox.ProxmoxStorageContent
import com.homelab.app.data.remote.dto.proxmox.ProxmoxStorageIso
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Locale

class ProxmoxRepositoryTest {
    private val http = RepositoryFixtures()
    private val repo = ProxmoxRepository(http.retrofit.create(ProxmoxApi::class.java))

    private fun rows(data: String) = http.enqueue("""{"data":[$data]}""")

    @Test
    fun clusterInventoryGroupsGuestsAndSkipsTemplates() =
        runBlocking {
            rows("""{"node":"a","status":"ONLINE","cpu":0.25,"mem":2,"maxmem":8,"uptime":90000}""")
            rows(
                """
            {"type":"qemu","node":"a","id":"qemu/10","status":"running"},
            {"type":"qemu","node":"a","vmid":11,"template":1},
            {"type":"lxc","node":"a","vmid":12,"status":"stopped"},
            {"type":"storage","node":"a","storage":"pool","disk":3,"maxdisk":4,"status":"available"}
            """,
            )

            val inventory = repo.loadInventory("lab")
            assertEquals(ProxmoxRepository.Inventory.Coverage.COMPLETE, inventory.coverage)
            val node = inventory.nodes.single()
            assertTrue(node.isOnline)
            assertEquals(25.0, node.cpuPercent, 0.001)
            assertEquals(25.0, node.memPercent, 0.001)
            assertEquals(0.0, node.diskPercent, 0.001)
            assertEquals("1d 1h", node.formattedUptime)
            val vm = inventory.vms.getValue("a").single()
            assertEquals("VM 10", vm.displayName)
            assertTrue(vm.isRunning)
            assertTrue(
                inventory.lxcs
                    .getValue("a")
                    .single()
                    .isStopped,
            )
            val disk = inventory.storage.getValue("a").single()
            assertTrue(disk.isActive)
            assertEquals(75.0, disk.usedPercent, 0.001)
            assertEquals(2, http.requests.size)
        }

    @Test
    fun missingGuestPlacementIsReportedWithoutLosingValidRows() =
        runBlocking {
            rows("""{"node":"a"}""")
            rows("""{"type":"qemu","id":"qemu/10"},{"type":"lxc","node":"a","vmid":12}""")
            val inventory = repo.loadInventory("lab")
            assertEquals(ProxmoxRepository.Inventory.Coverage.PARTIAL, inventory.coverage)
            assertEquals(listOf("qemu/10"), inventory.missing)
            assertEquals(
                12,
                inventory.lxcs
                    .getValue("a")
                    .single()
                    .vmid,
            )
        }

    @Test
    fun failedClusterQuerySkipsOfflineNodes() =
        runBlocking {
            rows("""{"node":"a","status":"offline"}""")
            http.enqueue("{}", 403)
            val inventory = repo.loadInventory("lab")
            assertEquals(listOf("cluster/resources", "a/offline"), inventory.missing)
            assertEquals(2, http.requests.size)
        }

    @Test
    fun nodeQueriesFilterTemplatesAndNormalizeTags() =
        runBlocking {
            rows("""{"vmid":1,"template":1},{"vmid":2,"tags":"blue; ; green","uptime":3660,"status":"paused"}""")
            rows("""{"vmid":3,"template":1},{"vmid":4,"tags":"red;","uptime":180,"status":"running"}""")
            val vm = repo.getVMs("lab", "a").single()
            assertTrue(vm.isPaused)
            assertEquals("1h 1m", vm.formattedUptime)
            assertEquals(listOf("blue", "green"), vm.tagList)
            val ct = repo.getLXCs("lab", "a").single()
            assertEquals("CT 4", ct.displayName)
            assertTrue(ct.isRunning)
            assertEquals("3m", ct.formattedUptime)
            assertEquals(listOf("red"), ct.tagList)
        }

    @Test
    fun storagePrefersReportedFractionAndGuardsZeroTotal() =
        runBlocking {
            rows(
                """{"storage":"pool","used_fraction":0.25,"used":2,"total":4,"content":"iso, backup, "},""" +
                    """{"storage":"empty","total":0}""",
            )
            val disks = repo.getStorage("lab", "a")
            assertEquals(25.0, disks.first().usedPercent, 0.001)
            assertEquals(listOf("iso", "backup"), disks.first().contentTypes)
            assertEquals(0.0, disks.last().usedPercent, 0.001)
        }

    @Test
    fun taskDurationSwitchesUnitsAtBoundaries() =
        runBlocking {
            rows(
                """{"upid":"one","starttime":1,"endtime":60},""" +
                    """{"upid":"two","starttime":1,"endtime":61},""" +
                    """{"upid":"three","starttime":1,"endtime":3601,"exitstatus":"OK"}""",
            )
            val tasks = repo.getTasks("lab", "a", 3)
            assertEquals(listOf("59s", "1m 0s", "1h 0m"), tasks.map { it.duration })
            assertTrue(tasks.last().isOk)
            assertFalse(tasks.last().isRunning)
            assertEquals(
                "3",
                http.requests
                    .single()
                    .url
                    .queryParameter("limit"),
            )
        }

    @Test
    fun replicationUsesGuestOverJobIdAndTruncatesFractionalSeconds() {
        val job =
            http.json.decodeFromString<ProxmoxReplicationJob>(
                """{"id":"7-0","guest":7,"disable":1,"duration":61.9}""",
            )
        assertFalse(job.isEnabled)
        assertEquals("7", job.guestId)
        assertEquals("1m 1s", job.formattedDuration)
        assertEquals("7-0", job.copy(guest = null).guestId)
        assertEquals("1h 0m", job.copy(duration = 3600.0).formattedDuration)
    }

    @Test
    fun storageFilesUseBinarySizeBoundaries() {
        val iso = http.json.decodeFromString<ProxmoxStorageIso>("""{"volid":"pool:iso/demo.iso"}""")
        val backup = http.json.decodeFromString<ProxmoxStorageContent>("""{"volid":"pool:backup/demo","protected":1}""")
        assertEquals("demo.iso", iso.name)
        assertTrue(backup.isProtected)
        assertEquals("-", iso.formattedSize)
        assertEquals("1023 B", backup.copy(size = 1023).formattedSize)
        listOf("KB", "MB", "GB", "TB").forEachIndexed { index, unit ->
            val bytes = 1L shl (10 * (index + 1))
            val expected = String.format(Locale.ROOT, "%.1f %s", 1.0, unit)
            assertEquals(expected, iso.copy(size = bytes).formattedSize)
            assertEquals(expected, backup.copy(size = bytes).formattedSize)
        }
    }

    @Test
    fun perNodeFallbackPreservesGuestsWhenStorageFails() =
        runBlocking {
            val fixtures =
                RepositoryFixtures(
                    mapOf(
                        "/api2/json/nodes" to """{"data":[{"node":"a","status":"online"}]}""",
                        "/api2/json/cluster/resources" to null,
                        "/api2/json/nodes/a/storage" to null,
                        "/api2/json/nodes/a/qemu" to """{"data":[{"vmid":1},{"vmid":2,"template":1}]}""",
                        "/api2/json/nodes/a/lxc" to """{"data":[{"vmid":3}]}""",
                    ),
                )
            val inventory = ProxmoxRepository(fixtures.retrofit.create(ProxmoxApi::class.java)).loadInventory("lab")
            assertEquals(listOf("cluster/resources", "a/storage"), inventory.missing)
            assertEquals(
                1,
                inventory.vms
                    .getValue("a")
                    .single()
                    .vmid,
            )
            assertEquals(
                3,
                inventory.lxcs
                    .getValue("a")
                    .single()
                    .vmid,
            )
            assertTrue(inventory.storage.isEmpty())
        }

    @Test
    fun successfulEmptyClusterIsDistinctFromPartialInventory() =
        runBlocking {
            rows("""{"node":"a","status":"online","uptime":0}""")
            rows("")
            val inventory = repo.loadInventory("lab")
            assertEquals(ProxmoxRepository.Inventory.Coverage.EMPTY, inventory.coverage)
            assertTrue(inventory.missing.isEmpty())
            assertEquals("-", inventory.nodes.single().formattedUptime)
            assertEquals(2, http.requests.size)
        }

    @Test
    fun guestUtilizationHandlesUnknownCapacityAndZeroUptime() =
        runBlocking {
            rows("""{"vmid":1,"cpu":0.5,"mem":8,"maxmem":0,"uptime":0,"status":"stopped"}""")
            rows("""{"vmid":2,"cpu":0.25,"mem":2,"maxmem":4,"uptime":90000}""")
            val vm = repo.getVMs("lab", "a").single()
            assertTrue(vm.isStopped)
            assertEquals(50.0, vm.cpuPercent, 0.001)
            assertEquals(0.0, vm.memPercent, 0.001)
            assertEquals("-", vm.formattedUptime)
            val ct = repo.getLXCs("lab", "a").single()
            assertEquals(25.0, ct.cpuPercent, 0.001)
            assertEquals(50.0, ct.memPercent, 0.001)
            assertEquals("1d 1h", ct.formattedUptime)
        }

    @Test
    fun nodeStatusReadsNestedFilesystemAndHandlesMissingTotals() =
        runBlocking {
            http.enqueue("""{"data":{"rootfs":{"used":3,"total":4},"swap":2,"maxswap":8,"uptime":3660}}""")
            http.enqueue("""{"data":{"rootfs":{"used":10},"maxswap":0}}""")
            val status = repo.getNodeStatus("lab", "a")
            assertEquals(75.0, status.rootfsPercent, 0.001)
            assertEquals(25.0, status.swapPercent, 0.001)
            assertEquals("1h 1m", status.formattedUptime)
            val incomplete = repo.getNodeStatus("lab", "a")
            assertEquals(0.0, incomplete.rootfsPercent, 0.001)
            assertEquals(0.0, incomplete.swapPercent, 0.001)
            assertEquals("-", incomplete.formattedUptime)
        }
}
