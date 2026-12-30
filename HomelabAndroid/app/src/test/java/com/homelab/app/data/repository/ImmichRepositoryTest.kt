package com.homelab.app.data.repository

import junit.framework.TestCase.assertEquals
import junit.framework.TestCase.assertNull
import junit.framework.TestCase.assertTrue
import kotlinx.serialization.json.Json
import org.junit.Test

class ImmichRepositoryTest {
    private fun json(raw: String) = Json.parseToJsonElement(raw)

    @Test
    fun `version supports stable and prerelease servers`() {
        assertEquals("v2.0.0", parseImmichVersion(json("""{"major":2,"minor":0,"patch":0}""")))
        assertEquals("v4.0.1", parseImmichVersion(json("""{"major":4,"minor":0,"patch":1,"prerelease":null}""")))
        assertEquals("v4.0.0-rc.0", parseImmichVersion(json("""{"major":4,"minor":0,"patch":0,"prerelease":0}""")))
    }

    @Test(expected = IllegalArgumentException::class)
    fun `version rejects other servers`() {
        parseImmichVersion(json("""{"version":"1.0"}"""))
    }

    @Test
    fun `user quota is optional and large values are preserved`() {
        val unlimited =
            parseImmichUser(
                json("""{"id":"u1","name":"Test","quotaSizeInBytes":null,"quotaUsageInBytes":5000000000}"""),
            )
        assertEquals("Test", unlimited.name)
        assertNull(unlimited.quotaSize)
        assertEquals(5_000_000_000L, unlimited.quotaUsage)
    }

    @Test
    fun `asset statistics are parsed`() {
        assertEquals(ImmichAssetStats(10, 2, 12), parseImmichAssetStats(json("""{"images":10,"videos":2,"total":12}""")))
    }

    @Test
    fun `server statistics sort users by usage and skip malformed rows`() {
        val stats =
            parseImmichServerStats(
                json(
                    """{"photos":3,"videos":1,"usage":300,"usageByUser":[null,{},
                    {"userId":"a","userName":"A","photos":1,"videos":0,"usage":100},
                    {"userId":"b","userName":"B","photos":2,"videos":1,"usage":200}]}""",
                ),
            )
        assertEquals(300L, stats.usage)
        assertEquals(listOf("B", "A"), stats.users.map { it.name })
    }

    @Test
    fun `albums sort by asset count and expose shared state`() {
        val albums =
            parseImmichAlbums(
                json(
                    """[1,{"albumName":"No id"},{"id":"a","albumName":"Small","assetCount":1,"shared":false},
                    {"id":"b","albumName":"Big","assetCount":9,"shared":true}]""",
                ),
            )
        assertEquals(listOf("Big", "Small"), albums.map { it.name })
        assertTrue(albums.first().shared)
    }
}
