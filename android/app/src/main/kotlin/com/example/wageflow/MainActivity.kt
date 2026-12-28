package com.example.wageflow

import android.content.Intent
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wageflow/updates")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "info" -> {
                    val network = getSystemService(CONNECTIVITY_SERVICE) as ConnectivityManager
                    result.success(mapOf(
                        "version" to packageManager.getPackageInfo(packageName, 0).versionName,
                        "metered" to network.isActiveNetworkMetered,
                        "allowed" to (Build.VERSION.SDK_INT < 26 || packageManager.canRequestPackageInstalls())
                    ))
                }
                "permission" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("settings", "Open Install unknown apps in Android Settings.", null)
                    }
                }
                "install" -> {
                    val version = call.argument<String>("version")!!
                    val digest = call.argument<String>("digest")!!
                    val size = call.argument<Int>("size")!!
                    thread(name = "Kooli release") {
                        try {
                            ReleaseInstaller(applicationContext).install(version, digest, size)
                            runOnUiThread { result.success(null) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("install", "Update failed verification or download.", null) }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
