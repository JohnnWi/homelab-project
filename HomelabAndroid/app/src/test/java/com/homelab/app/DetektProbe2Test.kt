package com.homelab.app

import org.junit.Assert.assertTrue
import org.junit.Test

class DetektProbe2Test {
    @Test
    fun probeLineBreaksDetektMaxLineLengthOnly() {
        val message = "detekt-probe: xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
        assertTrue(message.isNotEmpty())
    }
}
