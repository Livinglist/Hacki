package com.jiaqifeng.hacki.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import androidx.work.workDataOf

private const val STORY_SELECTOR_KEY = "storySelector"

internal fun Context.widgetPreferences() = getSharedPreferences("story_widgets", Context.MODE_PRIVATE)

internal fun Context.storySource(id: Int): StorySource {
    val saved = widgetPreferences().getString("source_$id", null)
    return StorySource.fromSavedName(saved) ?: StorySource.TOP
}

private fun Context.widgetIds() = AppWidgetManager.getInstance(this)
    .getAppWidgetIds(ComponentName(this, StoryWidgetProvider::class.java))

class StoryWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        enqueue(context, ids)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) {
        enqueue(context, intArrayOf(id))
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == REFRESH) {
            val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
            if (id in context.widgetIds()) enqueue(context, intArrayOf(id))
        } else {
            super.onReceive(context, intent)
        }
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        val editor = context.widgetPreferences().edit()
        ids.forEach { editor.remove("source_$it") }
        editor.apply()
    }

    override fun onRestored(context: Context, oldIds: IntArray, newIds: IntArray) {
        val editor = context.widgetPreferences().edit()
        oldIds.forEach { editor.remove("source_$it") }
        oldIds.forEachIndexed { index, id ->
            editor.putString("source_${newIds[index]}", context.storySource(id).name)
        }
        editor.apply()
    }

    companion object {
        internal const val REFRESH = "com.jiaqifeng.hacki.REFRESH_STORIES"

        internal fun updateTheme(context: Context, json: String) {
            val preferences = context.widgetPreferences()
            if (preferences.getString("theme", null) == json) return
            preferences.edit().putString("theme", json).apply()
            enqueue(context, context.widgetIds(), refresh = false)
        }

        internal fun updateStorySelector(context: Context, selector: String) {
            val preferences = context.widgetPreferences()
            if (preferences.getString(STORY_SELECTOR_KEY, DEFAULT_STORY_SELECTOR) == selector) return
            preferences.edit().putString(STORY_SELECTOR_KEY, selector).apply()
            val ids = context.widgetIds().filter { context.storySource(it).webPath != null }
            enqueue(context, ids.toIntArray())
        }

        internal fun enqueue(context: Context, ids: IntArray, refresh: Boolean = true) {
            ids.map { context.storySource(it) }.distinct().forEach { source ->
                val request = OneTimeWorkRequestBuilder<StoryWidgetWorker>()
                    .setInputData(workDataOf("source" to source.name, "refresh" to refresh))
                    .build()
                // A palette change should never cancel an in-flight feed request.
                WorkManager.getInstance(context).enqueueUniqueWork(
                    "stories-${source.name}-$refresh",
                    ExistingWorkPolicy.REPLACE,
                    request,
                )
            }
        }
    }
}

class StoryWidgetWorker(context: Context, parameters: WorkerParameters) : Worker(context, parameters) {
    override fun doWork(): Result {
        val source = StorySource.fromSavedName(inputData.getString("source")) ?: return Result.failure()
        val context = applicationContext
        val manager = AppWidgetManager.getInstance(context)
        val selector = context.widgetPreferences().getString(STORY_SELECTOR_KEY, null)
        val repository = StoryRepository(context.cacheDir, selector ?: DEFAULT_STORY_SELECTOR)
        val widgets = context.widgetIds()
            .filter { context.storySource(it) == source }
            .associateWith { WidgetSize.forWidget(manager.getAppWidgetOptions(it)) }
        if (widgets.isEmpty()) return Result.success()

        fun render(snapshot: StorySnapshot?, loading: Boolean) {
            val views = StoryWidgetViews(context, source)
            for ((id, size) in widgets) {
                // The user can switch feeds or resize while the network request is running.
                if (!isStopped && context.storySource(id) == source) {
                    manager.updateAppWidget(id, views.build(id, size, snapshot, loading))
                }
            }
        }

        val limit = widgets.values.maxOf { it.count }
        val refresh = inputData.getBoolean("refresh", false)
        render(repository.cached(source, limit), loading = refresh)
        if (refresh && !isStopped) {
            val snapshot = repository.refresh(source, limit)
            render(snapshot, loading = false)
            if (snapshot == null && runAttemptCount == 0) return Result.retry()
        }
        return Result.success()
    }
}
