package com.homelab.app.data.remote.dto.beszel

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BeszelSystemStatusTest {
    private fun system(status: String): BeszelSystem =
        BeszelSystem(
            id = "1",
            name = "srv",
            host = "h1",
            status = status,
        )

    @Test
    fun `up maps to UP and counts as online only`() {
        val system = system("up")
        assertEquals(BeszelSystemStatus.UP, system.systemStatus)
        assertTrue(system.isOnline)
        assertFalse(system.isOffline)
    }

    @Test
    fun `down maps to DOWN and counts as offline`() {
        val system = system("down")
        assertEquals(BeszelSystemStatus.DOWN, system.systemStatus)
        assertFalse(system.isOnline)
        assertTrue(system.isOffline)
    }

    @Test
    fun `paused is neutral and never counts as offline`() {
        val system = system("paused")
        assertEquals(BeszelSystemStatus.PAUSED, system.systemStatus)
        assertFalse(system.isOnline)
        assertFalse(system.isOffline)
    }

    @Test
    fun `pending is neutral and never counts as offline`() {
        val system = system("pending")
        assertEquals(BeszelSystemStatus.PENDING, system.systemStatus)
        assertFalse(system.isOnline)
        assertFalse(system.isOffline)
    }

    @Test
    fun `mapping is case and whitespace tolerant`() {
        assertEquals(BeszelSystemStatus.UP, BeszelSystemStatus.fromRaw(" UP "))
        assertEquals(BeszelSystemStatus.DOWN, BeszelSystemStatus.fromRaw("Down"))
        assertEquals(BeszelSystemStatus.PAUSED, BeszelSystemStatus.fromRaw("Paused"))
    }

    @Test
    fun `unknown or missing values map to UNKNOWN`() {
        assertEquals(BeszelSystemStatus.UNKNOWN, BeszelSystemStatus.fromRaw("restarting"))
        assertEquals(BeszelSystemStatus.UNKNOWN, BeszelSystemStatus.fromRaw(""))
        assertEquals(BeszelSystemStatus.UNKNOWN, BeszelSystemStatus.fromRaw(null))
    }

    @Test
    fun `offline count includes only down systems`() {
        val systems = listOf(system("up"), system("down"), system("paused"), system("pending"), system("down"))
        assertEquals(2, systems.count { it.isOffline })
        assertEquals(1, systems.count { it.isOnline })
    }
}
