package com.homelab.app

import org.junit.Assert.assertTrue
import org.junit.Test

class DetektProbeTest {

    @Test
    fun probeLineIsIntentionallyTooLongForDetekt() {
        val message = "detekt-probe: this single line is intentionally much longer than the one hundred and twenty character limit that the MaxLineLength rule enforces, so the new static analysis check on this pull request must fail"
        assertTrue(message.isNotEmpty())
    }
}
