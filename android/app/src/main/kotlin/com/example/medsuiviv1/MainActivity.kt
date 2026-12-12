package com.example.medsuiviv1

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "medisuivi/android_device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isEmulator" -> result.success(Build.HARDWARE in setOf("ranchu", "goldfish"))
                    else -> result.notImplemented()
                }
            }
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "medisuivi/local_ai")
        channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "cancel" -> LocalMedGemma.cancel(result)
                    "initialize", "generate", "reset", "release" -> LocalMedGemma.run(
                        applicationContext, call.method, call.argument<String>("message"),
                        call.argument<String>("responseLanguage"), result
                    ) { text -> channel.invokeMethod("partial", text) }

                    else -> result.notImplemented()
                }
            }
    }
}
