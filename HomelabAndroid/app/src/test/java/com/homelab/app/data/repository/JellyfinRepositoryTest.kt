package com.homelab.app.data.repository

import junit.framework.TestCase.assertEquals
import junit.framework.TestCase.assertFalse
import junit.framework.TestCase.assertNull
import junit.framework.TestCase.assertTrue
import kotlinx.serialization.json.Json
import org.junit.Test

class JellyfinRepositoryTest {
    @Test
    fun `action paths keep session ids in one segment`() {
        assertEquals("Sessions/s1/Playing/Pause", JellyfinCommand.Pause.path("s1"))
        assertEquals("Sessions/s1/Playing/Unpause", JellyfinCommand.Unpause.path("s1"))
        assertEquals("Sessions/s1/Playing/Stop", JellyfinCommand.Stop.path("s1"))
        assertEquals("Sessions/a%2Fb/Playing/Stop", JellyfinCommand.Stop.path("a/b"))
        assertEquals("Library/Refresh", JellyfinCommand.Refresh.path())
    }

    @Test
    fun `only 200 and 204 confirm actions`() {
        assertEquals(listOf(200, 204), (100..599).filter(::jellyfinActionSucceeded))
    }

    private fun json(raw: String) = Json.parseToJsonElement(raw)

    @Test
    fun `server info only requires the id`() {
        val full =
            parseJellyfinServerInfo(
                json("""{"Id":"s1","ServerName":"Test","Version":"10.8.13","OperatingSystem":"Linux"}"""),
            )
        assertEquals(JellyfinServerInfo("s1", "Test", "10.8.13", "Linux"), full)
        // Recent servers report an empty operating system.
        assertNull(parseJellyfinServerInfo(json("""{"Id":"s1","OperatingSystem":""}""")).operatingSystem)
    }

    @Test(expected = IllegalArgumentException::class)
    fun `server info rejects other servers`() {
        parseJellyfinServerInfo(json("""{"version":"1.0"}"""))
    }

    @Test
    fun `missing counts stay unknown`() {
        val counts = parseJellyfinCounts(json("""{"MovieCount":12,"SeriesCount":0,"EpisodeCount":340}"""))
        assertEquals(12L, counts.movies)
        assertEquals(0L, counts.series)
        assertEquals(340L, counts.episodes)
        assertNull(counts.books)
    }

    @Test
    fun `libraries skip malformed rows and allow mixed content`() {
        val libraries =
            parseJellyfinLibraries(
                json(
                    """{"Items":[null,{"Name":"No id"},{"Id":"a","Name":"Films","CollectionType":"movies"},
                    {"Id":"b","Name":"Mixed"}],"TotalRecordCount":4}""",
                ),
            )
        assertEquals(listOf("Films", "Mixed"), libraries.map { it.name })
        assertEquals(listOf("movies", null), libraries.map { it.collectionType })
    }

    @Test
    fun `sessions list playback first and then the latest activity`() {
        val sessions =
            parseJellyfinSessions(
                json(
                    """[1,{"UserName":"No id"},
                    {"Id":"old","LastActivityDate":"2026-01-01T10:00:00.0000000Z","NowPlayingItem":null},
                    {"Id":"new","LastActivityDate":"2026-01-01T12:00:00.0000000Z","PlayState":{"IsPaused":false}},
                    {"Id":"play","UserName":"Test","Client":"Web","DeviceName":"Browser",
                     "LastActivityDate":"2026-01-01T09:00:00.0000000Z",
                     "NowPlayingItem":{"Name":"Pilot","SeriesName":"Show"},"PlayState":{"IsPaused":true}}]""",
                ),
            )
        assertEquals(listOf("play", "new", "old"), sessions.map { it.id })
        assertEquals(JellyfinNowPlaying("Pilot", "Show"), sessions.first().nowPlaying)
        assertTrue(sessions.first().isPaused)
        assertNull(sessions[1].nowPlaying)
        assertFalse(sessions[1].isPaused)
    }
}
