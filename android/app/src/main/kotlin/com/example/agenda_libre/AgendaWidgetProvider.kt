package com.example.agenda_libre

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

/// Récepteur du widget d'écran d'accueil (home_widget 0.8.x).
/// Le contenu (titre + lignes du jour) est enregistré côté Dart dans les
/// SharedPreferences du widget (« widget_title » / « widget_body ») puis
/// affiché ici en RemoteViews. Un tap sur le widget ouvre l'application.
class AgendaWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val title = widgetData.getString("widget_title", "Kdenza") ?: "Kdenza"
        val body = widgetData.getString("widget_body", "…") ?: "…"
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.home_widget_layout).apply {
                setTextViewText(R.id.widget_title, title)
                setTextViewText(R.id.widget_body, body)
                // tap sur le widget → ouvre l'app
                val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
                setOnClickPendingIntent(
                    R.id.widget_root,
                    PendingIntent.getActivity(
                        context, 0, launch,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    ),
                )
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
