package com.tsumind.tmylink

// Phần thuần của WakeService, có test ở module app (WakeRulesTest.kt).
object WakeRules {
    // Dài hơn ngân sách của phía Dart (15 giây + dừng bộ máy) một chút để engine đóng êm; quá thì đóng cưỡng bức.
    const val LIMIT_SECONDS = 25L

    // Tin của máy chủ đơn vị là `{"t": "<chuỗi ngẫu nhiên>"}` (dong-bo.md mục 5a); tin khác bỏ qua.
    fun accepts(data: Map<String, String>): Boolean = data.keys == setOf("t") && data["t"]?.length in 16..64

    // Khoá mà SDK Firebase đọc để tự hiện thông báo (kèm ảnh từ URL) khi app ở nền, không qua onMessageReceived.
    fun isNotificationKey(key: String): Boolean = key.startsWith("gcm.n.") || key.startsWith("gcm.notification.")
}
