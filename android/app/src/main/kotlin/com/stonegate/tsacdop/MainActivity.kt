package com.stonegate.tsacdop

import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private lateinit var retainChannel: MethodChannel

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The audio engine can outlive the activity during background playback.
        val context = applicationContext
        MethodChannel(flutterEngine.dartExecutor, "com.stonegate.tsacdop/now_playing")
            .setMethodCallHandler { call, result ->
                if (call.method == "update") {
                    NowPlayingWidget.update(context, call.arguments as? Map<*, *>)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        retainChannel = MethodChannel(flutterEngine.dartExecutor, "android_app_retain").apply {
            setMethodCallHandler { method, result ->
                if (method.method == "sendToBackground") {
                    moveTaskToBack(true)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        retainChannel.setMethodCallHandler(null)
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
