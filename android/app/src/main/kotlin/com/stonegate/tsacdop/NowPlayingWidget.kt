package com.stonegate.tsacdop

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Shader
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.text.format.DateUtils
import android.util.SizeF
import android.util.TypedValue
import android.view.KeyEvent
import android.view.View
import android.widget.RemoteViews
import com.ryanheise.audioservice.MediaButtonReceiver
import java.util.concurrent.Executors

class NowPlayingWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        render(context, manager, ids)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) {
        render(context, manager, intArrayOf(id))
    }

    private class Episode(data: Map<*, *>) {
        val title = data["title"] as String
        val podcast = data["podcast"] as? String
        val artPath = data["artPath"] as? String
        val playing = data["playing"] == true
        val buffering = data["buffering"] == true
        val duration = (data["duration"] as Number).toLong()
        val speed = (data["speed"] as Number).toDouble()
        val rewind = data["rewind"] as Int
        val forward = data["forward"] as Int
        val surface = data.color("surface")
        val surfaceDark = data.color("surfaceDark")
        val accent = data.color("accent")
        val accentDark = data.color("accentDark")

        private val position = (data["position"] as Number).toLong()
        private val sampledAt = SystemClock.elapsedRealtime()

        // A new or resized widget can be drawn between two player samples.
        fun positionAt(now: Long): Long {
            val delta = if (playing && !buffering) ((now - sampledAt) * speed).toLong() else 0L
            return (position + delta).coerceIn(0L, duration.coerceAtLeast(0))
        }

        private fun Map<*, *>.color(key: String) = ColorStateList.valueOf((get(key) as Number).toInt())
    }

    companion object {
        private const val WIDE = 220f
        private const val TWO_LINES = 78f
        private const val TALL = 136f
        private const val ROOMY = 166f

        // The player and provider run in the same process. A widget added during
        // playback gets the current snapshot; a cold start never revives old media.
        private var episode: Episode? = null
        private var artwork: Bitmap? = null
        private var requestedPath: String? = null
        private val decoder = Executors.newSingleThreadExecutor()

        fun update(context: Context, data: Map<*, *>?) {
            val next = data?.let(::Episode)
            if (episode?.artPath != next?.artPath) {
                artwork = null
                requestedPath = null
            }
            episode = next
            refresh(context)
        }

        private fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val provider = ComponentName(context, NowPlayingWidget::class.java)
            render(context, manager, manager.getAppWidgetIds(provider))
        }

        private fun render(context: Context, manager: AppWidgetManager, ids: IntArray) {
            if (ids.isEmpty()) return
            val item = episode
            item?.artPath?.let { loadCover(context.applicationContext, it) }
            val views = WidgetViews(context, item, artwork)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val sizes = listOf(
                    SizeF(110f, 48f),
                    SizeF(WIDE, 48f),
                    SizeF(110f, TWO_LINES),
                    SizeF(WIDE, TWO_LINES),
                    SizeF(110f, TALL),
                    SizeF(WIDE, TALL),
                    SizeF(WIDE, ROOMY),
                )
                manager.updateAppWidget(ids, RemoteViews(sizes.associateWith(views::layout)))
            } else {
                for (id in ids) {
                    val options = manager.getAppWidgetOptions(id)
                    val portrait = SizeF(
                        options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH).toFloat(),
                        options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT).toFloat(),
                    )
                    val landscape = SizeF(
                        options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH).toFloat(),
                        options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT).toFloat(),
                    )
                    manager.updateAppWidget(id, RemoteViews(views.layout(landscape), views.layout(portrait)))
                }
            }
        }

        private fun loadCover(context: Context, path: String) {
            if (requestedPath == path) return
            requestedPath = path
            decoder.execute {
                val image = decodeCover(path) ?: return@execute
                Handler(Looper.getMainLooper()).post {
                    if (episode?.artPath == path) {
                        artwork = image
                        refresh(context)
                    }
                }
            }
        }

        // Bound both dimensions before decoding large podcast images for RemoteViews.
        private fun decodeCover(path: String): Bitmap? {
            val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(path, options)
            if (options.outWidth <= 0 || options.outHeight <= 0) return null
            options.inJustDecodeBounds = false
            options.inSampleSize = 1
            while (maxOf(options.outWidth, options.outHeight) / options.inSampleSize > 320) {
                options.inSampleSize *= 2
            }
            val source = BitmapFactory.decodeFile(path, options) ?: return null
            // Crop once so the same circular bitmap works in every launcher,
            // including those that don't support clipToOutline in RemoteViews.
            val edge = minOf(224, source.width, source.height)
            val shader = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
            val scale = edge.toFloat() / minOf(source.width, source.height)
            shader.setLocalMatrix(Matrix().apply {
                setScale(scale, scale)
                postTranslate((edge - source.width * scale) / 2, (edge - source.height * scale) / 2)
            })
            val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
            paint.shader = shader
            val result = Bitmap.createBitmap(edge, edge, Bitmap.Config.ARGB_8888)
            Canvas(result).drawCircle(edge / 2f, edge / 2f, edge / 2f, paint)
            return result
        }
    }

    private class WidgetViews(
        private val context: Context,
        private val item: Episode?,
        private val artwork: Bitmap?,
    ) {
        private val launch = PendingIntent.getActivity(
            context,
            0,
            Intent.makeMainActivity(ComponentName(context, MainActivity::class.java)),
            PendingIntent.FLAG_IMMUTABLE,
        )
        private val toggle by lazy { mediaButton(KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE) }
        private val rewind by lazy { mediaButton(KeyEvent.KEYCODE_MEDIA_REWIND) }
        private val forward by lazy { mediaButton(KeyEvent.KEYCODE_MEDIA_FAST_FORWARD) }
        private val next by lazy { mediaButton(KeyEvent.KEYCODE_MEDIA_NEXT) }

        fun layout(size: SizeF) =
            RemoteViews(context.packageName, R.layout.now_playing_widget).apply {
                val wide = size.width >= WIDE
                val tall = size.height >= TALL
                val roomy = tall && wide && size.height >= ROOMY
                val twoLines = roomy || (!tall && size.height >= TWO_LINES)
                val active = item != null
                val spinning = item?.playing == true
                setOnClickPendingIntent(R.id.widget_root, launch)
                setTextViewText(R.id.widget_title, item?.title ?: context.getString(R.string.widget_app_name))
                setInt(R.id.widget_title, "setMaxLines", if (twoLines && active) 2 else 1)
                setTextViewTextSize(R.id.widget_title, TypedValue.COMPLEX_UNIT_SP, if (roomy) 17f else 14f)
                show(R.id.widget_controls, tall && active)
                show(R.id.widget_next, wide && active)
                bindCover(spinning)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val edge = if (roomy) 64f else 48f
                    setViewLayoutWidth(R.id.widget_cover_button, edge, TypedValue.COMPLEX_UNIT_DIP)
                    setViewLayoutHeight(R.id.widget_cover_button, edge, TypedValue.COMPLEX_UNIT_DIP)
                }
                val label = when {
                    item == null -> R.string.widget_app_name
                    spinning -> R.string.widget_pause
                    else -> R.string.widget_play
                }
                setContentDescription(R.id.widget_cover_button, context.getString(label))
                setOnClickPendingIntent(R.id.widget_cover_button, if (active) toggle else launch)
                val subtitle = when {
                    item == null -> context.getString(R.string.widget_idle)
                    item.buffering -> context.getString(R.string.widget_buffering)
                    else -> item.podcast ?: context.getString(R.string.widget_app_name)
                }
                setTextViewText(R.id.widget_podcast, subtitle)
                val countdown = !tall && item != null && item.duration > 0 && !item.buffering
                show(R.id.widget_podcast, !countdown)
                show(R.id.widget_remaining, countdown)
                if (item == null) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        setColorStateList(R.id.widget_root, "setBackgroundTintList", R.color.widget_surface)
                    }
                    return@apply
                }

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    setColorStateList(
                        R.id.widget_root, "setBackgroundTintList",
                        item.surface, item.surfaceDark,
                    )
                    if (tall) {
                        setColorStateList(
                            R.id.widget_progress, "setProgressTintList",
                            item.accent, item.accentDark,
                        )
                        setColorStateList(
                            R.id.widget_toggle, "setBackgroundTintList",
                            item.accent, item.accentDark,
                        )
                    }
                }
                bindTime(item, wide, tall)
                if (wide) setOnClickPendingIntent(R.id.widget_next, next)
                if (tall) {
                    val icon = if (spinning) R.drawable.widget_pause else R.drawable.widget_play
                    setImageViewResource(R.id.widget_toggle, icon)
                    setContentDescription(R.id.widget_toggle, context.getString(label))
                    setOnClickPendingIntent(R.id.widget_toggle, toggle)
                    setTextViewText(R.id.widget_rewind_label, if (wide) "${item.rewind}s" else "")
                    setTextViewText(R.id.widget_forward_label, if (wide) "${item.forward}s" else "")
                    setOnClickPendingIntent(R.id.widget_rewind, rewind)
                    setOnClickPendingIntent(R.id.widget_forward, forward)
                }
            }

        private fun RemoteViews.bindCover(spinning: Boolean) {
            show(R.id.widget_art, !spinning)
            show(R.id.widget_play_overlay, item != null && !spinning)
            // Detach the flipper on pause so the launcher stops scheduling turns.
            val slot = R.id.widget_animation_slot
            removeAllViews(slot)
            if (!spinning) {
                setCoverImage(R.id.widget_art)
                return
            }
            val cover = RemoteViews(context.packageName, R.layout.widget_rotating_cover)
            cover.setCoverImage(R.id.widget_spinning_art)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                // Keep the current turn across progress updates and artwork loads.
                addStableView(slot, cover, R.id.widget_spinning_art)
            } else {
                addView(slot, cover)
            }
        }

        private fun RemoteViews.setCoverImage(id: Int) {
            if (artwork != null) setImageViewBitmap(id, artwork)
            else setImageViewResource(id, R.mipmap.ic_launcher_round)
        }

        private fun RemoteViews.bindTime(item: Episode, wide: Boolean, tall: Boolean) {
            val known = item.duration > 0
            val running = item.playing && !item.buffering
            val now = SystemClock.elapsedRealtime()
            val position = item.positionAt(now)
            if (tall) {
                val value = if (known) (position * 1000 / item.duration).toInt() else 0
                setProgressBar(R.id.widget_progress, 1000, value, false)
                show(R.id.widget_times, known)
            }
            if (!known) return
            val id = if (tall) R.id.widget_elapsed else R.id.widget_remaining
            val format = if (wide && !tall) context.getString(R.string.widget_time_left) else "%s"
            setChronometerCountDown(id, !tall)
            val base = if (tall) now - position else now + item.duration - position
            setChronometer(id, base, format, running && item.speed == 1.0)
            if (!running || item.speed != 1.0) {
                val seconds = (if (tall) position else item.duration - position) / 1000
                setTextViewText(id, format.format(DateUtils.formatElapsedTime(seconds)))
            }
            if (tall) setTextViewText(R.id.widget_duration, DateUtils.formatElapsedTime(item.duration / 1000))
        }

        private fun RemoteViews.show(id: Int, visible: Boolean) {
            setViewVisibility(id, if (visible) View.VISIBLE else View.GONE)
        }

        private fun mediaButton(key: Int): PendingIntent {
            val intent = Intent(context, MediaButtonReceiver::class.java)
                .setAction(Intent.ACTION_MEDIA_BUTTON)
                .putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(KeyEvent.ACTION_DOWN, key))
            return PendingIntent.getBroadcast(context, key, intent, PendingIntent.FLAG_IMMUTABLE)
        }
    }
}
