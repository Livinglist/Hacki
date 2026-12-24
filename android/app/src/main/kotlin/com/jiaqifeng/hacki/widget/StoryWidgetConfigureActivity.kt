package com.jiaqifeng.hacki.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.os.Bundle
import android.widget.ArrayAdapter
import android.widget.ListView
import com.jiaqifeng.hacki.R

class StoryWidgetConfigureActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        val result = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
        setResult(RESULT_CANCELED, result)
        val manager = AppWidgetManager.getInstance(this)
        if (manager.getAppWidgetInfo(id)?.provider != ComponentName(this, StoryWidgetProvider::class.java)) {
            finish()
            return
        }

        setTitle(R.string.story_widget_source)
        val sources = StorySource.entries
        setContentView(ListView(this).apply {
            choiceMode = ListView.CHOICE_MODE_SINGLE
            adapter = ArrayAdapter(context, android.R.layout.simple_list_item_single_choice, sources.map { it.label })
            setItemChecked(sources.indexOf(storySource(id)), true)
            setOnItemClickListener { _, _, position, _ ->
                val source = sources[position]
                widgetPreferences().edit().putString("source_$id", source.name).apply()
                // Android skips the initial onUpdate when a configuration activity is present.
                val size = WidgetSize.forWidget(manager.getAppWidgetOptions(id))
                manager.updateAppWidget(id, StoryWidgetViews(context, source).build(id, size, null, loading = true))
                StoryWidgetProvider.enqueue(context, intArrayOf(id))
                setResult(RESULT_OK, result)
                finish()
            }
        })
    }
}
