package com.homelab.app.data.repository

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class NavidromeRepositoryTest {
    private fun ok(fields: String) =
        parseNavidromeResponse(
            """{"subsonic-response":{"status":"ok","version":"1.16.1",$fields}}""",
        )

    @Test
    fun `ping supports optional OpenSubsonic metadata`() {
        val server = parseNavidromeServer(ok(""""type":"navidrome","serverVersion":"0.55.0""""))
        assertEquals(NavidromeServer("1.16.1", "navidrome", "0.55.0"), server)
        assertNull(parseNavidromeServer(ok(""""type":null""")).serverVersion)
    }

    @Test(expected = NavidromeAuthException::class)
    fun `code 40 rejects credentials`() {
        parseNavidromeResponse("""{"subsonic-response":{"status":"failed","error":{"code":40,"message":"invalid"}}}""")
    }

    @Test(expected = IllegalArgumentException::class)
    fun `other failures are not empty results`() {
        parseNavidromeResponse("""{"subsonic-response":{"status":"failed","error":{"code":70}}}""")
    }

    @Test
    fun `empty now playing accepts omitted entries`() {
        assertTrue(parseNavidromePlaying(ok(""""nowPlaying":{}""")).isEmpty())
        assertTrue(parseNavidromePlaying(ok(""""nowPlaying":{"entry":[]}""")).isEmpty())
    }

    @Test
    fun `recent albums preserve server order`() {
        val albums =
            parseNavidromeAlbums(
                ok(
                    """"albumList2":{"album":[{"id":"a","name":"First","artist":"A","year":2024},{"id":"b","name":"Second"}]}""",
                ),
            )
        assertEquals(listOf(NavidromeAlbum("First", "A", "2024"), NavidromeAlbum("Second", null, null)), albums)
    }

    @Test
    fun `library combines indexes and only reports explicit song totals`() {
        val library =
            parseNavidromeLibrary(
                ok(
                    """"artists":{"index":[{"artist":[{"albumCount":2}]},{"artist":[{"albumCount":3}]}]}""",
                ),
            )
        assertEquals(NavidromeLibrary(2, 5), library)
        assertNull(parseNavidromeSongs(ok(""""searchResult3":{}""")))
        assertEquals(42L, parseNavidromeSongs(ok(""""searchResult3":{"totalHits":42}""")))
    }
}
