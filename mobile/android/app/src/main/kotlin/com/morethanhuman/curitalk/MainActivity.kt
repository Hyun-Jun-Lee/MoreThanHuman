package com.morethanhuman.curitalk

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.morethanhuman.curitalk.snackwidget.SnackWidgetStore
import com.morethanhuman.curitalk.snackwidget.SnackWidget
import androidx.glance.appwidget.updateAll
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch
import org.json.JSONObject

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.morethanhuman.curitalk/snack_widget")
            .setMethodCallHandler { call, result ->
                try {
                    val snapshot = when (call.method) {
                        "read" -> SnackWidgetStore.read(this)
                        "command" -> SnackWidgetStore.command(this, call.arguments as String)
                        "clear" -> SnackWidgetStore.command(this, JSONObject().put("type", "clear").toString())
                        else -> { result.notImplemented(); return@setMethodCallHandler }
                    }
                    result.success(if (call.method == "clear") null else snapshot)
                    MainScope().launch { try { SnackWidget().updateAll(applicationContext) } catch (_: Exception) { /* 다음 갱신에서 복구해요. */ } }
                } catch (_: Exception) { result.error("SNACK_STORAGE", "Snack state could not be saved", null) }
            }
    }
}
