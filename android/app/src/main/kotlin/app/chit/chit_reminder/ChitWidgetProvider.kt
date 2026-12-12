package app.chit.chit_reminder

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Home-screen widget: what is still left to do today. Data comes from Flutter (lib/services/widget_service.dart). */
class ChitWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.chit_widget).apply {
                setTextViewText(R.id.widget_title, widgetData.getString("widget_title", "Today"))
                setTextViewText(R.id.widget_summary, widgetData.getString("widget_summary", "Open Chit to get started"))
                setTextViewText(R.id.widget_items, widgetData.getString("widget_items", ""))
                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
                )
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
