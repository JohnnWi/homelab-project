package com.homelab.app.data.repository

import junit.framework.TestCase.assertEquals
import junit.framework.TestCase.assertNull
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import org.junit.Test

class HomeAssistantRepositoryTest {
    private fun parse(raw: String) = parseHomeAssistantStates(Json.parseToJsonElement(raw).jsonArray)

    @Test
    fun `states expose domain name value and timestamp`() {
        val entity = parse(
            """[{"entity_id":"sensor.test","state":"21.5","last_changed":"2026-01-01T10:00:00+00:00",
                "attributes":{"friendly_name":"Test","unit_of_measurement":"°C"}}]"""
        ).single()
        assertEquals("sensor", entity.domain)
        assertEquals("Test", entity.name)
        assertEquals("21.5 °C", entity.state)
        assertEquals("2026-01-01T10:00:00+00:00", entity.changed)
    }

    @Test
    fun `missing attributes fall back and unavailable states omit the unit`() {
        val entities = parse(
            """[{"entity_id":"light.test","state":"on"},
                {"entity_id":"sensor.test","state":"unavailable","attributes":{"unit_of_measurement":"W"}}]"""
        )
        assertEquals("light.test", entities[0].name)
        assertNull(entities[0].changed)
        assertEquals("unavailable", entities[1].state)
    }

    @Test
    fun `malformed rows are skipped`() {
        assertEquals(0, parse("""[null, 1, {}, {"entity_id":"invalid"}, {"entity_id":".x"}, {"entity_id":"x."}]""").size)
    }
}
