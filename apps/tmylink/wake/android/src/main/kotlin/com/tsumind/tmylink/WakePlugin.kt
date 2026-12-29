package com.tsumind.tmylink

import android.os.Handler
import android.os.Looper
import com.google.android.gms.tasks.Task
import com.google.firebase.messaging.FirebaseMessaging
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.CopyOnWriteArraySet

// Kênh mã đánh thức cho mọi engine: giao diện và engine nền của WorkManager (gia hạn mỗi ngày). Lỗi chỉ trả tên loại, không kèm nội dung.
class WakePlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, CHANNEL).also { it.setMethodCallHandler(this) }
        attached += this
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        attached -= this
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "token" -> answer(result) { it.token }
            "delete" -> answer(result) { it.deleteToken() }
            else -> result.notImplemented()
        }
    }

    // Không có cấu hình Firebase ⇒ getInstance ném IllegalStateException; máy không có dịch vụ Google Play ⇒ Task hỏng.
    private fun answer(result: MethodChannel.Result, ask: (FirebaseMessaging) -> Task<*>) {
        val task = try {
            ask(FirebaseMessaging.getInstance())
        } catch (_: IllegalStateException) {
            return result.error("wake.unavailable", null, null)
        }
        task.addOnCompleteListener { t ->
            if (t.isSuccessful) result.success(t.result as? String) else result.error("wake.failed", null, null)
        }
    }

    companion object {
        private const val CHANNEL = "com.tsumind.tmylink/wake"
        private val attached = CopyOnWriteArraySet<WakePlugin>()

        // Google đổi mã: báo engine đang chạy để gửi lại. App đang đóng ⇒ lần mở app hoặc lượt nền kế tự gửi mã mới.
        internal fun tokenChanged() {
            Handler(Looper.getMainLooper()).post { attached.forEach { it.channel?.invokeMethod("changed", null) } }
        }
    }
}
