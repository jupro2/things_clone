package com.local.things_clone

import android.Manifest
import android.app.AlarmManager
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.CalendarContract
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

class MainActivity : FlutterActivity() {
    companion object {
        private const val CALENDAR_CHANNEL = "com.local.things_clone/calendar"
        private const val PLATFORM_CHANNEL = "com.local.things_clone/platform"
        private const val REQ_READ_CALENDAR = 9102

        const val ACTION_QUICK_ADD = "com.local.things_clone.QUICK_ADD"
        const val ACTION_QUICK_ADD_TODAY = "com.local.things_clone.QUICK_ADD_TODAY"
        const val ACTION_OPEN_TODAY = "com.local.things_clone.OPEN_TODAY"
        const val ACTION_QUICK_FIND = "com.local.things_clone.QUICK_FIND"
        const val ACTION_OPEN_TODO = "com.local.things_clone.OPEN_TODO"
        const val EXTRA_TODO_ID = "todo_id"
    }

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var platformChannel: MethodChannel? = null
    private var pendingLaunchAction: Map<String, Any?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        captureExternalIntent(intent, notifyLive = false)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureExternalIntent(intent, notifyLive = true)
    }

    private fun captureExternalIntent(intent: Intent?, notifyLive: Boolean) {
        if (intent == null) return
        val action = intent.action ?: return

        val payload: Map<String, Any?>? = when (action) {
            ACTION_QUICK_ADD -> mapOf("type" to "quick_add", "target" to "inbox")
            ACTION_QUICK_ADD_TODAY -> mapOf("type" to "quick_add", "target" to "today")
            ACTION_OPEN_TODAY -> mapOf("type" to "open_today")
            ACTION_QUICK_FIND -> mapOf("type" to "quick_find")
            ACTION_OPEN_TODO -> {
                val todoId = intent.getStringExtra(EXTRA_TODO_ID)
                if (!todoId.isNullOrBlank()) {
                    mapOf("type" to "open_todo", "todoId" to todoId)
                } else {
                    mapOf("type" to "open_today")
                }
            }
            Intent.ACTION_SEND -> {
                if (intent.type?.startsWith("text/") == true) {
                    val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)?.trim() ?: ""
                    val sharedText = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim() ?: ""
                    if (subject.isNotEmpty() || sharedText.isNotEmpty()) {
                        parseSharedTitleAndNotes(subject, sharedText)
                    } else null
                } else null
            }
            Intent.ACTION_PROCESS_TEXT -> {
                val selected = intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)
                    ?.toString()
                    ?.trim() ?: ""
                if (selected.isNotEmpty()) {
                    parseSharedTitleAndNotes("", selected)
                } else null
            }
            else -> null
        }

        if (payload != null) {
            // Clear action so configuration changes don't replay the same intent
            intent.action = Intent.ACTION_MAIN
            if (notifyLive && platformChannel != null) {
                platformChannel?.invokeMethod("onExternalAction", payload)
            } else {
                pendingLaunchAction = payload
            }
        }
    }

    private fun parseSharedTitleAndNotes(subject: String, rawText: String): Map<String, Any?> {
        if (subject.isNotEmpty() && rawText.isNotEmpty() && subject != rawText) {
            return mapOf(
                "type" to "shared_text",
                "title" to subject,
                "notes" to rawText
            )
        }
        val lines = rawText.lines().map { it.trim() }.filter { it.isNotEmpty() }
        if (lines.size >= 2) {
            return mapOf(
                "type" to "shared_text",
                "title" to lines.first(),
                "notes" to lines.drop(1).joinToString("\n")
            )
        }
        // Single-line text containing a URL (e.g. "文章标题 https://example.com")
        val urlIdx = rawText.indexOf("http://").takeIf { it >= 0 }
            ?: rawText.indexOf("https://").takeIf { it >= 0 }
        if (urlIdx != null && urlIdx > 0) {
            val head = rawText.substring(0, urlIdx).trim().trimEnd('-', '—', '|', '：', ':')
            val tail = rawText.substring(urlIdx).trim()
            if (head.isNotEmpty()) {
                return mapOf(
                    "type" to "shared_text",
                    "title" to head,
                    "notes" to tail
                )
            }
        }
        return mapOf(
            "type" to "shared_text",
            "title" to rawText.take(140),
            "notes" to if (rawText.length > 140) rawText else ""
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 1. Existing Calendar MethodChannel
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CALENDAR_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPermission" -> {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.READ_CALENDAR
                        ) == PackageManager.PERMISSION_GRANTED
                        result.success(granted)
                    }

                    "requestPermission" -> {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.READ_CALENDAR
                        ) == PackageManager.PERMISSION_GRANTED
                        if (granted) {
                            result.success(true)
                        } else {
                            pendingPermissionResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.READ_CALENDAR),
                                REQ_READ_CALENDAR
                            )
                        }
                    }

                    "getEvents" -> {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.READ_CALENDAR
                        ) == PackageManager.PERMISSION_GRANTED
                        if (!granted) {
                            result.success(emptyList<Map<String, Any?>>())
                            return@setMethodCallHandler
                        }
                        val startMillis = (call.argument<Number>("startMillis"))?.toLong() ?: 0L
                        val endMillis = (call.argument<Number>("endMillis"))?.toLong() ?: 0L
                        try {
                            result.success(queryCalendarInstances(startMillis, endMillis))
                        } catch (_: Exception) {
                            result.success(emptyList<Map<String, Any?>>())
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        // 2. Android Platform, Reminder Diagnostics, Shortcuts, Share & Widget Channel
        val pChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PLATFORM_CHANNEL)
        platformChannel = pChannel
        pChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getLocalTimezone" -> {
                    result.success(TimeZone.getDefault().id)
                }

                "getReminderDiagnostics" -> {
                    val notificationsEnabled =
                        NotificationManagerCompat.from(this).areNotificationsEnabled()
                    val alarmManager = getSystemService(Context.ALARM_SERVICE) as? AlarmManager
                    val exactAlarmsAllowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        alarmManager?.canScheduleExactAlarms() ?: true
                    } else {
                        true
                    }
                    val powerManager = getSystemService(Context.POWER_SERVICE) as? PowerManager
                    val ignoringBatteryOptimizations =
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            powerManager?.isIgnoringBatteryOptimizations(packageName) ?: true
                        } else {
                            true
                        }
                    result.success(
                        mapOf(
                            "notificationsEnabled" to notificationsEnabled,
                            "exactAlarmsAllowed" to exactAlarmsAllowed,
                            "ignoringBatteryOptimizations" to ignoringBatteryOptimizations
                        )
                    )
                }

                "openNotificationSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                            putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (_: Exception) {
                        openAppDetailsFallback()
                        result.success(false)
                    }
                }

                "openExactAlarmSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        try {
                            val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                                data = Uri.parse("package:$packageName")
                            }
                            startActivity(intent)
                            result.success(true)
                            return@setMethodCallHandler
                        } catch (_: Exception) {
                        }
                    }
                    openAppDetailsFallback()
                    result.success(false)
                }

                "requestIgnoreBatteryOptimizations" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        try {
                            val intent =
                                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                                    data = Uri.parse("package:$packageName")
                                }
                            startActivity(intent)
                            result.success(true)
                            return@setMethodCallHandler
                        } catch (_: Exception) {
                            try {
                                startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                                result.success(true)
                                return@setMethodCallHandler
                            } catch (_: Exception) {
                            }
                        }
                    }
                    openAppDetailsFallback()
                    result.success(false)
                }

                "consumeInitialLaunchAction" -> {
                    val action = pendingLaunchAction
                    pendingLaunchAction = null
                    result.success(action)
                }

                "updateTodayWidget" -> {
                    val json = call.argument<String>("payloadJson") ?: "{}"
                    TodayWidgetProvider.saveAndRefresh(this, json)
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun openAppDetailsFallback() {
        try {
            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:$packageName")
            }
            startActivity(intent)
        } catch (_: Exception) {
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_READ_CALENDAR) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }

    private fun queryCalendarInstances(
        startMillis: Long,
        endMillis: Long
    ): List<Map<String, Any?>> {
        val uriBuilder = CalendarContract.Instances.CONTENT_URI.buildUpon()
        ContentUris.appendId(uriBuilder, startMillis)
        ContentUris.appendId(uriBuilder, endMillis)

        val projection = arrayOf(
            CalendarContract.Instances.EVENT_ID,
            CalendarContract.Instances.TITLE,
            CalendarContract.Instances.BEGIN,
            CalendarContract.Instances.END,
            CalendarContract.Instances.ALL_DAY,
            CalendarContract.Instances.DISPLAY_COLOR,
            CalendarContract.Instances.CALENDAR_DISPLAY_NAME
        )

        val events = mutableListOf<Map<String, Any?>>()
        contentResolver.query(
            uriBuilder.build(),
            projection,
            "${CalendarContract.Instances.VISIBLE} = 1",
            null,
            "${CalendarContract.Instances.ALL_DAY} DESC, ${CalendarContract.Instances.BEGIN} ASC"
        )?.use { cursor ->
            val idxId = cursor.getColumnIndex(CalendarContract.Instances.EVENT_ID)
            val idxTitle = cursor.getColumnIndex(CalendarContract.Instances.TITLE)
            val idxBegin = cursor.getColumnIndex(CalendarContract.Instances.BEGIN)
            val idxEnd = cursor.getColumnIndex(CalendarContract.Instances.END)
            val idxAllDay = cursor.getColumnIndex(CalendarContract.Instances.ALL_DAY)
            val idxColor = cursor.getColumnIndex(CalendarContract.Instances.DISPLAY_COLOR)
            val idxCalName = cursor.getColumnIndex(CalendarContract.Instances.CALENDAR_DISPLAY_NAME)

            while (cursor.moveToNext()) {
                val title = if (idxTitle >= 0) cursor.getString(idxTitle) ?: "" else ""
                if (title.isBlank()) continue
                val id = if (idxId >= 0) cursor.getLong(idxId).toString() else ""
                val begin = if (idxBegin >= 0) cursor.getLong(idxBegin) else 0L
                val end = if (idxEnd >= 0) cursor.getLong(idxEnd) else begin
                val allDay = if (idxAllDay >= 0) cursor.getInt(idxAllDay) == 1 else false
                val color = if (idxColor >= 0) cursor.getInt(idxColor) else 0xFF2E7CF6.toInt()
                val calName = if (idxCalName >= 0) cursor.getString(idxCalName) ?: "" else ""

                events.add(
                    mapOf(
                        "id" to "${id}_$begin",
                        "title" to title,
                        "startMillis" to begin,
                        "endMillis" to end,
                        "allDay" to allDay,
                        "color" to color,
                        "calendarName" to calName
                    )
                )
            }
        }
        return events
    }
}
