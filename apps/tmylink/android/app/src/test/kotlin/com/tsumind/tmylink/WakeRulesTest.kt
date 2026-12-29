package com.tsumind.tmylink

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WakeRulesTest {
    @Test
    fun chiNhanDungMotTruongT() {
        assertTrue(WakeRules.accepts(mapOf("t" to "A".repeat(22))))
        assertFalse(WakeRules.accepts(emptyMap()))
        assertFalse(WakeRules.accepts(mapOf("t" to "")))
        assertFalse(WakeRules.accepts(mapOf("t" to "A".repeat(65))))
        assertFalse(WakeRules.accepts(mapOf("t" to "A".repeat(22), "noi_dung" to "x")))
        assertFalse(WakeRules.accepts(mapOf("noi_dung" to "A".repeat(22))))
    }
}
