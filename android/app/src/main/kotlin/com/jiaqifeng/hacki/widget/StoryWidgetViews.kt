package com.jiaqifeng.hacki.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.net.Uri
import android.os.Bundle
import android.text.format.DateUtils
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import com.jiaqifeng.hacki.MainActivity
import com.jiaqifeng.hacki.R
import com.jiaqifeng.hacki.widget.StoryWidgetTheme.Color

internal data class StoryLayout(
    val count: Int,
    val titleSize: Float,
    val lines: Int,
    val excerptLines: Int = 0,
) {
    companion object {
        fun forSize(width: Int, height: Int): StoryLayout {
            if (width < 210 || height < 110) {
                return when {
                    height < 105 -> StoryLayout(1, 14f, 1)
                    height < 134 -> StoryLayout(1, 14f, 2, 1)
                    // Allow 15dp per excerpt line below the title, metadata and footer.
                    else -> StoryLayout(1, 16f, 3, ((height - 118) / 15).coerceAtMost(3))
                }
            }
            if (height < 130) return StoryLayout(3, 12f, 1)
            if (height < 260) return StoryLayout(3, 15f, 1)

            val count = if (height < 430) 6 else 10
            // Reserve the footer, padding and metadata before allowing a second title line.
            val rowHeight = (height - 28) / count
            return StoryLayout(count, 16f, if (rowHeight >= 54) 2 else 1)
        }
    }
}

internal data class WidgetSize(val portrait: StoryLayout, val landscape: StoryLayout) {
    val count = maxOf(portrait.count, landscape.count)

    companion object {
        fun forWidget(options: Bundle): WidgetSize {
            // Launchers supply the narrowest width and tallest height in portrait.
            val minWidth = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250)
            val maxHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 140)
            return WidgetSize(
                StoryLayout.forSize(minWidth, maxHeight),
                StoryLayout.forSize(
                    options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, minWidth),
                    options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, maxHeight),
                ),
            )
        }
    }
}

internal class StoryWidgetViews(private val context: Context, private val source: StorySource) {
    private val theme = StoryWidgetTheme(
        context.widgetPreferences().getString("theme", null),
        context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK ==
            Configuration.UI_MODE_NIGHT_YES,
    )

    fun build(id: Int, size: WidgetSize, snapshot: StorySnapshot?, loading: Boolean): RemoteViews {
        val portrait = layout(id, size.portrait, snapshot, loading)
        if (size.portrait == size.landscape || snapshot == null) return portrait
        return RemoteViews(layout(id, size.landscape, snapshot, loading), portrait)
    }

    private fun layout(id: Int, size: StoryLayout, snapshot: StorySnapshot?, loading: Boolean): RemoteViews {
        val count = size.count
        val views = RemoteViews(context.packageName, R.layout.story_widget)
        theme.paint(views, R.id.widget_background, "setColorFilter", Color.BACKGROUND)

        val configure = Intent(context, StoryWidgetConfigureActivity::class.java)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
        views.setOnClickPendingIntent(
            R.id.widget_source,
            PendingIntent.getActivity(context, id, configure, PendingIntent.FLAG_IMMUTABLE),
        )
        views.setContentDescription(
            R.id.widget_source,
            context.getString(R.string.story_widget_change_source, source.label),
        )
        theme.text(views, R.id.widget_source, source.label.uppercase(), Color.METADATA)

        val refresh = PendingIntent.getBroadcast(
            context, id,
            Intent(context, StoryWidgetProvider::class.java)
                .setAction(StoryWidgetProvider.REFRESH)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id),
            PendingIntent.FLAG_IMMUTABLE,
        )
        views.setOnClickPendingIntent(R.id.widget_refresh, refresh)
        val fetchedAt = snapshot?.fetchedAt
        val dateFlags = DateUtils.FORMAT_ABBREV_MONTH or DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_NO_YEAR
        val timeFlags = DateUtils.FORMAT_SHOW_TIME
        val timestamp = fetchedAt?.let { DateUtils.formatDateTime(context, it, dateFlags or timeFlags) }
        views.setContentDescription(
            R.id.widget_refresh,
            if (timestamp == null) context.getString(R.string.story_widget_refresh)
            else context.getString(R.string.story_widget_last_update, timestamp),
        )
        val label = when {
            fetchedAt == null -> "↻"
            count > 1 -> "↻ $timestamp"
            else -> {
                val flags = if (DateUtils.isToday(fetchedAt)) timeFlags else dateFlags
                "↻ " + DateUtils.formatDateTime(context, fetchedAt, flags)
            }
        }
        theme.text(views, R.id.widget_refresh, label, Color.METADATA)

        views.removeAllViews(R.id.widget_stories)
        views.setViewVisibility(R.id.widget_status, if (snapshot == null) View.VISIBLE else View.GONE)
        views.setViewVisibility(R.id.widget_stories, if (snapshot == null) View.GONE else View.VISIBLE)
        if (snapshot == null) {
            val message = if (loading) R.string.story_widget_loading else R.string.story_widget_error
            theme.text(views, R.id.widget_status, context.getString(message), Color.TITLE)
            views.setOnClickPendingIntent(R.id.widget_status, refresh)
        } else {
            snapshot.stories.take(count).forEachIndexed { index, story ->
                views.addView(R.id.widget_stories, row(story, size, index))
            }
        }
        return views
    }

    private fun row(story: Story, size: StoryLayout, index: Int): RemoteViews {
        val single = size.count == 1
        val layout = if (single) R.layout.story_widget_single else R.layout.story_widget_row
        val views = RemoteViews(context.packageName, layout)
        theme.text(views, R.id.widget_title, story.title, Color.TITLE)
        views.setTextViewTextSize(R.id.widget_title, TypedValue.COMPLEX_UNIT_DIP, size.titleSize)
        views.setInt(R.id.widget_title, "setMaxLines", size.lines)
        theme.text(views, R.id.widget_metadata, story.metadata(), Color.METADATA)
        theme.paint(views, R.id.widget_divider, "setBackgroundColor", Color.METADATA)
        if (single) {
            val domain = story.domain
            val excerpt = story.text
            if (domain.isEmpty() || size.lines == 1) {
                views.setViewVisibility(R.id.widget_domain, View.GONE)
            } else {
                theme.text(views, R.id.widget_domain, domain, Color.BODY)
            }
            // A link and an excerpt compete for the same line in the smallest layout.
            val lines = size.excerptLines - if (domain.isEmpty()) 0 else 1
            if (lines < 1 || excerpt.isEmpty()) {
                views.setViewVisibility(R.id.widget_excerpt, View.GONE)
            } else {
                views.setInt(R.id.widget_excerpt, "setMaxLines", lines)
                theme.text(views, R.id.widget_excerpt, excerpt, Color.BODY)
            }
        } else if (index == 0) {
            views.setViewVisibility(R.id.widget_divider, View.GONE)
        }

        val intent = Intent(context, MainActivity::class.java)
            .setAction(Intent.ACTION_VIEW)
            .setData(Uri.parse("https://news.ycombinator.com/item?id=${story.id}"))
        views.setOnClickPendingIntent(
            R.id.widget_row,
            PendingIntent.getActivity(context, story.id, intent, PendingIntent.FLAG_IMMUTABLE),
        )
        return views
    }
}
