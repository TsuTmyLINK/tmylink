package com.tsumind.tmylink

import android.content.Intent
import android.os.Handler
import android.os.Looper
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

// Máy chủ đơn vị đánh thức app: tin chỉ có một chuỗi ngẫu nhiên, không dữ liệu nào trong tin được đọc hay hiện. Chạy một lượt đồng bộ ngắn
// bằng engine ngầm; không dịch vụ tiền cảnh. FCM gọi onMessageReceived tuần tự ở luồng nền và giữ máy thức tới khi hàm này trả về.
class WakeService : FirebaseMessagingService() {
    // Tin kiểu "notification" được SDK tự hiện khi app ở nền. Gỡ phần đó trước để mọi tin đều đi qua WakeRules.accepts; vẫn gọi super để
    // SDK báo đã nhận và nhả khoá thức.
    override fun handleIntent(intent: Intent) {
        intent.extras?.keySet()?.filter(WakeRules::isNotificationKey)?.forEach(intent::removeExtra)
        super.handleIntent(intent)
    }

    override fun onMessageReceived(message: RemoteMessage) {
        if (!WakeRules.accepts(message.data)) return
        val main = Handler(Looper.getMainLooper())
        val done = CountDownLatch(1)
        var engine: FlutterEngine? = null // chỉ đụng tới ở luồng chính
        main.post {
            try {
                val loader = FlutterInjector.instance().flutterLoader()
                loader.startInitialization(applicationContext)
                loader.ensureInitializationComplete(applicationContext, null)
                val e = FlutterEngine(applicationContext).also { engine = it }
                MethodChannel(e.dartExecutor.binaryMessenger, RUN_CHANNEL).setMethodCallHandler { call, result ->
                    result.success(null)
                    if (call.method == "done") done.countDown()
                }
                e.dartExecutor.executeDartEntrypoint(
                    DartExecutor.DartEntrypoint(loader.findAppBundlePath(), ENTRY_LIBRARY, ENTRY_FUNCTION),
                )
            } catch (_: Throwable) {
                // Không ghi log; lượt 15 phút của WorkManager làm thay.
                done.countDown()
            }
        }
        try {
            done.await(WakeRules.LIMIT_SECONDS, TimeUnit.SECONDS)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        } finally {
            main.post { engine?.destroy() }
        }
    }

    override fun onNewToken(token: String) = WakePlugin.tokenChanged()

    private companion object {
        const val RUN_CHANNEL = "com.tsumind.tmylink/wake_run"

        // Khớp lib/src/services/unit_wake_native.dart (test/unit_wake_test.dart đối chiếu).
        const val ENTRY_LIBRARY = "package:tmylink/src/services/unit_wake_native.dart"
        const val ENTRY_FUNCTION = "unitWakeMain"
    }
}
