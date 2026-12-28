package com.local.things_clone

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject

class TodayWidgetProvider : AppWidgetProvider() {
    companion object {
        private const val PREFS_NAME = "things_widget_prefs"
        private const val KEY_PAYLOAD = "today_payload_json"

        fun saveAndRefresh(context: Context, payloadJson: String) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY_PAYLOAD, payloadJson)
                .apply()
            refreshAll(context)
        }

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, TodayWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            if (ids.isNotEmpty()) {
                for (id in ids) {
                    updateSingleWidget(context, manager, id)
                }
            }
        }

        private fun buildLaunchPendingIntent(
            context: Context,
            requestCode: Int,
            action: String,
            todoId: String? = null
        ): PendingIntent {
            val intent = Intent(context, MainActivity::class.java).apply {
                this.action = action
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                if (todoId != null) {
                    putExtra(MainActivity.EXTRA_TODO_ID, todoId)
                }
            }
            return PendingIntent.getActivity(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }

        private fun updateSingleWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val views = RemoteViews(context.packageName, R.layout.today_widget)
            val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .getString(KEY_PAYLOAD, null)

            var totalCount = 0
            var urgentCount = 0
            var items = JSONArray()
            if (!raw.isNullOrBlank()) {
                try {
                    val obj = JSONObject(raw)
                    totalCount = obj.optInt("totalCount", 0)
                    urgentCount = obj.optInt("urgentCount", 0)
                    items = obj.optJSONArray("items") ?: JSONArray()
                } catch (_: Exception) {
                }
            }

            // Header clicks -> Open Today; "+" button -> Quick Add To Today
            val openTodayPi = buildLaunchPendingIntent(
                context,
                1000,
                MainActivity.ACTION_OPEN_TODAY
            )
            val quickAddPi = buildLaunchPendingIntent(
                context,
                1001,
                MainActivity.ACTION_QUICK_ADD_TODAY
            )
            views.setOnClickPendingIntent(R.id.widget_root, openTodayPi)
            views.setOnClickPendingIntent(R.id.widget_header, openTodayPi)
            views.setOnClickPendingIntent(R.id.widget_add_btn, quickAddPi)

            views.setTextViewText(R.id.widget_count, if (totalCount > 0) "$totalCount" else "")
            if (urgentCount > 0) {
                views.setViewVisibility(R.id.widget_urgent_badge, View.VISIBLE)
                views.setTextViewText(R.id.widget_urgent_badge, "$urgentCount")
            } else {
                views.setViewVisibility(R.id.widget_urgent_badge, View.GONE)
            }

            val rowIds = intArrayOf(
                R.id.widget_row_1,
                R.id.widget_row_2,
                R.id.widget_row_3,
                R.id.widget_row_4,
                R.id.widget_row_5
            )
            val textIds = intArrayOf(
                R.id.widget_row_1_text,
                R.id.widget_row_2_text,
                R.id.widget_row_3_text,
                R.id.widget_row_4_text,
                R.id.widget_row_5_text
            )
            val metaIds = intArrayOf(
                R.id.widget_row_1_meta,
                R.id.widget_row_2_meta,
                R.id.widget_row_3_meta,
                R.id.widget_row_4_meta,
                R.id.widget_row_5_meta
            )

            if (items.length() == 0) {
                views.setViewVisibility(R.id.widget_empty, View.VISIBLE)
                for (rid in rowIds) {
                    views.setViewVisibility(rid, View.GONE)
                }
                views.setViewVisibility(R.id.widget_more_footer, View.GONE)
            } else {
                views.setViewVisibility(R.id.widget_empty, View.GONE)
                for (i in rowIds.indices) {
                    if (i < items.length()) {
                        val item = items.optJSONObject(i)
                        val id = item?.optString("id", "") ?: ""
                        val title = item?.optString("title", "无标题待办") ?: "无标题待办"
                        val meta = item?.optString("meta", "") ?: ""
                        val isUrgent = item?.optBoolean("urgent", false) ?: false

                        views.setViewVisibility(rowIds[i], View.VISIBLE)
                        views.setTextViewText(textIds[i], title)
                        views.setTextViewText(metaIds[i], meta)
                        views.setTextColor(
                            metaIds[i],
                            ContextCompatColor.resolveMetaColor(context, isUrgent)
                        )
                        if (id.isNotEmpty()) {
                            views.setOnClickPendingIntent(
                                rowIds[i],
                                buildLaunchPendingIntent(
                                    context,
                                    1100 + i,
                                    MainActivity.ACTION_OPEN_TODO,
                                    id
                                )
                            )
                        }
                    } else {
                        views.setViewVisibility(rowIds[i], View.GONE)
                    }
                }

                val extra = totalCount - items.length()
                if (extra > 0) {
                    views.setViewVisibility(R.id.widget_more_footer, View.VISIBLE)
                    views.setTextViewText(R.id.widget_more_footer, "还有 $extra 项今日待办...")
                } else {
                    views.setViewVisibility(R.id.widget_more_footer, View.GONE)
                }
            }

            manager.updateAppWidget(appWidgetId, views)
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (id in appWidgetIds) {
            updateSingleWidget(context, appWidgetManager, id)
        }
    }
}

private object ContextCompatColor {
    fun resolveMetaColor(context: Context, urgent: Boolean): Int {
        val resId = if (urgent) R.color.widget_red else R.color.widget_text_secondary
        return context.resources.getColor(resId, context.theme)
    }
}
