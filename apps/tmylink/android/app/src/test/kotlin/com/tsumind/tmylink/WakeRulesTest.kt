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

    @Test
    fun goPhanThongBaoTruocKhiSdkTuHien() {
        for (k in listOf("gcm.n.e", "gcm.n.title", "gcm.n.image", "gcm.notification.e", "gcm.notification.body")) {
            assertTrue(k, WakeRules.isNotificationKey(k))
        }
        for (k in listOf("t", "google.message_id", "message_type", "from", "token")) assertFalse(k, WakeRules.isNotificationKey(k))
        // Thiếu hàm ghi đè này thì SDK tự hiện tin "notification" khi app ở nền.
        WakeService::class.java.getDeclaredMethod("handleIntent", android.content.Intent::class.java)
    }
}
