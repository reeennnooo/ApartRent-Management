package com.apartrent.management

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val UPDATER_CHANNEL = "com.apartrent.management/app_updater"
        private const val WA_REMINDER_CHANNEL = "com.apartrent.management/wa_reminder"
        private const val REQ_POST_NOTIFICATIONS = 4001
    }

    private var pendingOpenWaH2Queue: Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (intent?.getBooleanExtra(WaReminderNotificationHelper.EXTRA_OPEN_WA_H2_QUEUE, false) == true) {
            pendingOpenWaH2Queue = true
        }
        WaReminderNotificationHelper.ensureChannel(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            !WaReminderNotificationHelper.hasNotificationPermission(this)
        ) {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                REQ_POST_NOTIFICATIONS,
            )
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.getBooleanExtra(WaReminderNotificationHelper.EXTRA_OPEN_WA_H2_QUEUE, false)) {
            pendingOpenWaH2Queue = true
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            UPDATER_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "canRequestPackageInstalls" -> {
                    val allowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                        packageManager.canRequestPackageInstalls()
                    result.success(allowed)
                }

                "openUnknownSourcesSettings" -> {
                    openUnknownSourcesSettings()
                    result.success(true)
                }

                "installApk" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath.isNullOrBlank()) {
                        result.error("INVALID_PATH", "Path berkas APK kosong.", null)
                        return@setMethodCallHandler
                    }
                    val apkFile = File(filePath)
                    if (!apkFile.exists()) {
                        result.error("FILE_NOT_FOUND", "Berkas APK tidak ditemukan.", null)
                        return@setMethodCallHandler
                    }

                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        !packageManager.canRequestPackageInstalls()
                    ) {
                        openUnknownSourcesSettings()
                        result.success("permission_requested")
                        return@setMethodCallHandler
                    }

                    try {
                        val contentUri = FileProvider.getUriForFile(
                            this,
                            "$packageName.updater.fileprovider",
                            apkFile,
                        )
                        val installIntent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(
                                contentUri,
                                "application/vnd.android.package-archive",
                            )
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        startActivity(installIntent)
                        result.success("launched")
                    } catch (e: Exception) {
                        result.error(
                            "INSTALL_ERROR",
                            e.localizedMessage ?: "Gagal membuka installer Android.",
                            null,
                        )
                    }
                }

                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            WA_REMINDER_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "syncWaReminderSchedule" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    WaReminderJobService.scheduleOrCancel(applicationContext, enabled)
                    result.success(true)
                }

                "showWaReminderNotification" -> {
                    val title = call.argument<String>("title")
                        ?: "PT Sahabat Sakinah Amanah"
                    val body = call.argument<String>("body") ?: ""
                    WaReminderNotificationHelper.show(applicationContext, title, body)
                    result.success(true)
                }

                "consumeOpenWaQueueIntent" -> {
                    val shouldOpen = pendingOpenWaH2Queue
                    pendingOpenWaH2Queue = false
                    result.success(shouldOpen)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun openUnknownSourcesSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName"),
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        }
    }
}
