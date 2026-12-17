package com.local.things_clone

import android.Manifest
import android.content.ContentUris
import android.content.pm.PackageManager
import android.provider.CalendarContract
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CALENDAR_CHANNEL = "com.local.things_clone/calendar"
        private const val REQ_READ_CALENDAR = 9102
    }

    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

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
                        } catch (e: Exception) {
                            result.success(emptyList<Map<String, Any?>>())
                        }
                    }

                    else -> result.notImplemented()
                }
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
